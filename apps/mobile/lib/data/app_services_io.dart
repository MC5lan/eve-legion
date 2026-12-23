import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:eve_client/eve_client.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/config/app_config.dart';
import '../core/navigation/app_navigator.dart';
import '../core/storage/secret_store.dart';
import 'eve_auth_presenters.dart';
import 'eve_auth_service.dart';
import 'local_host_manager.dart';
import 'remote_host_profile.dart';
import 'remote_host_store.dart';
import 'ssh_host_connection.dart';
import 'ssh_key_tools.dart';
import '../l10n/l10n.dart';

class HostSwitchResult {
  const HostSwitchResult({required this.profile, required this.workspace});

  final HostUserProfile? profile;
  final WorkspaceAccess? workspace;
}

class _OpenedHost {
  const _OpenedHost({
    required this.client,
    required this.profile,
    required this.workspace,
    this.remoteProfile,
    this.sshConnection,
  });

  final HostApiClient client;
  final HostUserProfile? profile;
  final WorkspaceAccess? workspace;
  final RemoteHostProfile? remoteProfile;
  final SshHostConnection? sshConnection;
}

class AppServices {
  AppServices._({
    required this.config,
    required this.storage,
    required this.localHost,
    required this.localHostInfo,
    required this.eveAuth,
    required this.localHostTokenKey,
    required this._remoteStore,
    required this._remoteProfiles,
  });

  final AppConfig config;
  final SecretStore storage;
  final LocalHostManager localHost;
  final LocalHostInfo localHostInfo;
  final EveAuthService eveAuth;
  final List<int> localHostTokenKey;
  final RemoteHostStore _remoteStore;

  HostApiClient? _host;
  HostUserProfile? _initialProfile;
  WorkspaceAccess? _initialWorkspace;
  RemoteHostProfile? _activeRemote;
  SshHostConnection? _remoteConnection;
  List<RemoteHostProfile> _remoteProfiles;
  String? _startupMessage;

  HostApiClient get host =>
      _host ?? (throw StateError('AppServices has not been initialized'));
  HostUserProfile? get initialProfile => _initialProfile;
  WorkspaceAccess? get initialWorkspace => _initialWorkspace;
  String? get startupMessage => _startupMessage;

  bool get isWeb => false;
  bool get isRemoteActive => _activeRemote != null;
  RemoteHostProfile? get activeRemoteProfile => _activeRemote;
  List<RemoteHostProfile> get remoteHostProfiles =>
      List<RemoteHostProfile>.unmodifiable(_remoteProfiles);

  String get activeHostId => _activeRemote?.id ?? 'local';
  String get activeHostLabel => _activeRemote?.displayName ?? tr('本机主机');
  String get hostModeLabel =>
      _activeRemote == null ? tr('本机嵌入主机') : tr('SSH 远程主机');
  String get footerHostLabel => _activeRemote != null
      ? trf('远程主机 {0} · SSH {1}@{2}', [
          _activeRemote!.displayName,
          _activeRemote!.username,
          _activeRemote!.host,
        ])
      : trf('本机主机 {0}:{1}', [localHostInfo.baseUri.host, localHostInfo.port]);

  String get _workspaceStorageKey => _activeRemote == null
      ? SecretKeys.selectedWorkspace
      : SecretKeys.remoteHostWorkspacePrefix + _activeRemote!.id;

  static Future<AppServices> bootstrap({AppConfig? configOverride}) async {
    final config = configOverride ?? const AppConfig();
    final storage = SecretStore();

    final support = await getApplicationSupportDirectory();
    final dataDir = Directory(p.join(support.path, 'eve_legion'));
    await dataDir.create(recursive: true);

    var keyRaw = await storage.read(SecretKeys.localHostTokenKey);
    if (keyRaw == null || keyRaw.isEmpty) {
      keyRaw = _base64Url(
        List<int>.generate(32, (_) => Random.secure().nextInt(256)),
      );
      await storage.write(SecretKeys.localHostTokenKey, keyRaw);
    }
    final tokenKey = base64Url.decode(base64Url.normalize(keyRaw));

    final localSecret = _base64Url(
      List<int>.generate(32, (_) => Random.secure().nextInt(256)),
    );
    final localHost = LocalHostManager();
    final hostInfo = await localHost.start(
      clientId: config.eveClientId,
      dbPath: p.join(dataDir.path, 'host.sqlite3'),
      tokenEncryptionKey: tokenKey,
      localSecret: localSecret,
      version: AppConfig.appVersion,
    );

    final remoteStore = RemoteHostStore(storage);
    final remoteProfiles = await remoteStore.listProfiles();
    final eveAuth = EveAuthService(
      clientId: config.eveClientId,
      redirectUri: config.eveRedirectUri,
      presenter: InAppWebViewEveAuthPresenter(navigatorKey: appNavigatorKey),
    );
    final services = AppServices._(
      config: config,
      storage: storage,
      localHost: localHost,
      localHostInfo: hostInfo,
      eveAuth: eveAuth,
      localHostTokenKey: tokenKey,
      remoteStore: remoteStore,
      remoteProfiles: remoteProfiles,
    );
    await services._initialize();
    return services;
  }

  Future<void> _initialize() async {
    final selectedId = await _remoteStore.readSelectedRemoteHost();
    final selected = selectedId == null ? null : _findRemoteProfile(selectedId);
    if (selectedId != null && selected == null) {
      await _remoteStore.writeSelectedRemoteHost(null);
    }
    if (selected != null) {
      try {
        final opened = await _openRemote(selected);
        _commit(opened);
        await _remoteStore.writeSelectedRemoteHost(selected.id);
        return;
      } on Object {
        _startupMessage = trf('无法连接远程主机“{0}”，已切回本机主机。', [selected.displayName]);
      }
    }
    final opened = await _openLocal();
    _commit(opened);
  }

  Future<WorkspaceAccess?> resolveWorkspace(
    HostUserProfile profile, {
    String? preferredId,
  }) async {
    final preferred = preferredId ?? await storage.read(_workspaceStorageKey);
    return _resolveWorkspaceFor(
      host,
      profile,
      workspaceKey: _workspaceStorageKey,
      preferredId: preferred,
    );
  }

  Future<void> rememberWorkspace(String workspaceId) =>
      storage.write(_workspaceStorageKey, workspaceId);

  Future<void> clearSelectedWorkspace() => storage.delete(_workspaceStorageKey);

  Future<HostSwitchResult> activateLocalHost() async {
    final opened = await _openLocal();
    _commit(opened);
    await _remoteStore.writeSelectedRemoteHost(null);
    _startupMessage = null;
    return HostSwitchResult(
      profile: opened.profile,
      workspace: opened.workspace,
    );
  }

  Future<HostSwitchResult> activateRemoteHost(String profileId) async {
    final profile = _findRemoteProfile(profileId);
    if (profile == null) {
      throw SshConnectionException(tr('远程主机配置不存在，请重新添加。'));
    }
    final opened = await _openRemote(profile);
    _commit(opened);
    await _remoteStore.writeSelectedRemoteHost(profile.id);
    _startupMessage = null;
    return HostSwitchResult(
      profile: opened.profile,
      workspace: opened.workspace,
    );
  }

  Future<void> probeRemoteHost(String profileId) async {
    final profile = _findRemoteProfile(profileId);
    if (profile == null) {
      throw SshConnectionException(tr('远程主机配置不存在，请重新添加。'));
    }
    final privateKeyPem = await _remoteStore.readPrivateKey(profile.id);
    if (privateKeyPem == null || privateKeyPem.isEmpty) {
      throw SshConnectionException(tr('该主机没有 SSH 私钥，请删除后重新添加。'));
    }
    final connection = await SshHostConnection.connect(
      profile: profile,
      privateKeyPem: privateKeyPem,
    );
    try {
      final client = HostApiClient(baseUri: connection.baseUri);
      try {
        await client.health();
      } finally {
        client.close();
      }
    } finally {
      await connection.close();
    }
  }

  Future<void> trustRemoteHostKey(
    String profileId, {
    required String keyType,
    required String fingerprint,
  }) async {
    final profile = _findRemoteProfile(profileId);
    if (profile == null) {
      throw SshConnectionException(tr('远程主机配置不存在，请重新添加。'));
    }
    final updated = profile.withKnownHostKey(
      type: keyType,
      fingerprint: fingerprint,
    );
    _remoteProfiles = await _remoteStore.upsert(updated);
  }

  Future<RemoteHostProfile> createRemoteHostProfile({
    required String label,
    required String host,
    required int sshPort,
    required String username,
    required int remoteApiPort,
  }) async {
    final cleanHost = host.trim();
    final cleanUser = username.trim();
    if (cleanHost.isEmpty) throw ArgumentError(tr('主机地址不能为空'));
    if (cleanUser.isEmpty) throw ArgumentError(tr('SSH 用户名不能为空'));
    if (sshPort < 1 || sshPort > 65535) throw ArgumentError(tr('SSH 端口无效'));
    if (remoteApiPort < 1 || remoteApiPort > 65535) {
      throw ArgumentError(tr('主机 API 端口无效'));
    }
    final id = _randomId();
    final key = SshKeyTools.generateEd25519(
      comment:
          'eve-legion-${cleanHost.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_')}',
    );
    final profile = RemoteHostProfile(
      id: id,
      label: label.trim(),
      host: cleanHost,
      sshPort: sshPort,
      username: cleanUser,
      remoteApiPort: remoteApiPort,
      publicKeyOpenSsh: key.publicKeyOpenSsh,
      createdAt: DateTime.now().toUtc(),
    );
    await _remoteStore.writePrivateKey(id, key.privateKeyPem);
    try {
      _remoteProfiles = await _remoteStore.upsert(profile);
    } on Object {
      await _remoteStore.delete(id);
      rethrow;
    }
    return profile;
  }

  Future<void> deleteRemoteHostProfile(String id) async {
    if (_activeRemote?.id == id) {
      throw SshConnectionException(tr('请先切回本机主机，再删除当前远程主机。'));
    }
    _remoteProfiles = await _remoteStore.delete(id);
    if (await _remoteStore.readSelectedRemoteHost() == id) {
      await _remoteStore.writeSelectedRemoteHost(null);
    }
  }

  Future<void> dispose() async {
    _host?.close();
    await _remoteConnection?.close();
    await localHost.dispose();
  }

  RemoteHostProfile? _findRemoteProfile(String id) {
    for (final profile in _remoteProfiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  Future<_OpenedHost> _openLocal() async {
    final client = _newLocalClient(await _readLocalSession());
    try {
      final profile = await _readProfile(client);
      final workspace = profile == null
          ? null
          : await _resolveWorkspaceFor(
              client,
              profile,
              workspaceKey: SecretKeys.selectedWorkspace,
              preferredId: await storage.read(SecretKeys.selectedWorkspace),
            );
      return _OpenedHost(
        client: client,
        profile: profile,
        workspace: workspace,
      );
    } on Object {
      client.close();
      rethrow;
    }
  }

  Future<_OpenedHost> _openRemote(RemoteHostProfile profile) async {
    final privateKeyPem = await _remoteStore.readPrivateKey(profile.id);
    if (privateKeyPem == null || privateKeyPem.isEmpty) {
      throw SshConnectionException(tr('该主机没有 SSH 私钥，请删除后重新添加。'));
    }
    final connection = await SshHostConnection.connect(
      profile: profile,
      privateKeyPem: privateKeyPem,
    );
    final client = _newRemoteClient(
      profile: profile,
      baseUri: connection.baseUri,
      session: await _remoteStore.readSession(profile.id),
    );
    try {
      final profileData = await _readProfile(client);
      final workspace = profileData == null
          ? null
          : await _resolveWorkspaceFor(
              client,
              profileData,
              workspaceKey: SecretKeys.remoteHostWorkspacePrefix + profile.id,
              preferredId: await _remoteStore.readSelectedWorkspace(profile.id),
            );
      return _OpenedHost(
        client: client,
        profile: profileData,
        workspace: workspace,
        remoteProfile: profile,
        sshConnection: connection,
      );
    } on Object {
      client.close();
      await connection.close();
      rethrow;
    }
  }

  Future<HostUserProfile?> _readProfile(HostApiClient client) async {
    if (client.session == null) return null;
    try {
      return await client.me();
    } on HostApiException catch (error) {
      if (error.statusCode == 401) {
        client.setSession(null);
        return null;
      }
      rethrow;
    }
  }

  Future<WorkspaceAccess?> _resolveWorkspaceFor(
    HostApiClient client,
    HostUserProfile profile, {
    required String workspaceKey,
    String? preferredId,
  }) async {
    if (profile.workspaces.isEmpty) {
      await storage.delete(workspaceKey);
      return null;
    }
    var selected = profile.workspaces.first;
    if (preferredId != null) {
      for (final workspace in profile.workspaces) {
        if (workspace.id == preferredId) {
          selected = workspace;
          break;
        }
      }
    }
    final access = await client.getWorkspace(selected.id);
    await storage.write(workspaceKey, selected.id);
    return access;
  }

  void _commit(_OpenedHost opened) {
    final previousHost = _host;
    final previousConnection = _remoteConnection;
    _host = opened.client;
    _initialProfile = opened.profile;
    _initialWorkspace = opened.workspace;
    _activeRemote = opened.remoteProfile;
    _remoteConnection = opened.sshConnection;
    previousHost?.close();
    if (previousConnection != null) {
      unawaited(previousConnection.close());
    }
  }

  HostApiClient _newLocalClient(HostSession? session) {
    final client = HostApiClient(
      baseUri: localHostInfo.baseUri,
      localSecret: localHostInfo.secret,
      session: session,
    );
    client.onSessionChanged = (next) {
      unawaited(_persistLocalSession(next));
    };
    return client;
  }

  HostApiClient _newRemoteClient({
    required RemoteHostProfile profile,
    required Uri baseUri,
    HostSession? session,
  }) {
    final client = HostApiClient(baseUri: baseUri, session: session);
    client.onSessionChanged = (next) {
      unawaited(_remoteStore.writeSession(profile.id, next));
    };
    return client;
  }

  Future<HostSession?> _readLocalSession() async {
    final savedRaw = await storage.read(SecretKeys.localHostSession);
    if (savedRaw == null || savedRaw.isEmpty) return null;
    try {
      return HostSession.fromJson(jsonDecode(savedRaw) as Map<String, dynamic>);
    } on Object {
      await storage.delete(SecretKeys.localHostSession);
      return null;
    }
  }

  Future<void> _persistLocalSession(HostSession? session) async {
    if (session == null) {
      await storage.delete(SecretKeys.localHostSession);
    } else {
      await storage.write(
        SecretKeys.localHostSession,
        jsonEncode(session.toJson()),
      );
    }
  }
}

String _base64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

String _randomId() {
  final random = Random.secure();
  return _base64Url(List<int>.generate(12, (_) => random.nextInt(256)));
}
