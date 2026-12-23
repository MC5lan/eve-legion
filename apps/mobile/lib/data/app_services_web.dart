import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:eve_client/eve_client.dart';
import 'package:eve_core/eve_core.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../core/config/app_config.dart';
import '../core/storage/secret_store.dart';
import '../core/web_base.dart';
import '../l10n/l10n.dart';
import 'eve_auth_service.dart';
import 'remote_host_profile.dart';

class HostSwitchResult {
  const HostSwitchResult({required this.profile, required this.workspace});

  final HostUserProfile? profile;
  final WorkspaceAccess? workspace;
}

class _WebConfigFile {
  const _WebConfigFile({
    required this.clientId,
    required this.redirectUri,
    required this.apiBaseUrl,
  });

  final String clientId;
  final String redirectUri;
  final String apiBaseUrl;
}

Uri _defaultWebRedirect() {
  final base = Uri.base.resolve(webBaseHref()).toString();
  return Uri.parse(base);
}

Future<_WebConfigFile?> _readWebConfig() async {
  try {
    final response = await http
        .get(
          webAssetUri('config.json').replace(
            queryParameters: {
              ...webAssetUri('config.json').queryParameters,
              'ts': '${DateTime.now().millisecondsSinceEpoch}',
            },
          ),
          headers: const {'cache-control': 'no-cache'},
        )
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return null;
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) return null;
    final clientId = (data['eveClientId'] as String?)?.trim() ?? '';
    final redirectUri = (data['eveRedirectUri'] as String?)?.trim() ?? '';
    final apiBaseUrl = (data['apiBaseUrl'] as String?)?.trim() ?? '';
    if (clientId.isEmpty) return null;
    return _WebConfigFile(
      clientId: clientId,
      redirectUri: redirectUri.isEmpty
          ? _defaultWebRedirect().toString()
          : redirectUri,
      apiBaseUrl: apiBaseUrl.isEmpty ? Uri.base.origin : apiBaseUrl,
    );
  } on Object {
    return null;
  }
}

/// Browser-side EVE PKCE flow:
/// 1. `authorize()` stores PKCE verifier/state in localStorage and sends the
///    browser to EVE SSO (the returned future intentionally never completes
///    because the page unloads).
/// 2. On return to `/auth/callback`, `AppServices.bootstrap()` exchanges the
///    code directly with EVE's token endpoint (it sends CORS `*`), logs in or
///    authorizes data on the EVE Legion host, then reloads the app signed in.
class WebEveAuthService {
  WebEveAuthService({
    required this.storage,
    required this.clientId,
    required this.redirectUri,
  });

  final SecretStore storage;
  final String clientId;
  final String redirectUri;
  final Random _random = Random.secure();

  Future<EveTokenResponse> authorize(List<String> scopes) async {
    if (clientId.trim().isEmpty) {
      throw const EveAuthException(
        'not_configured',
        'EVE_CLIENT_ID is not configured on this server.',
      );
    }
    final pkce = generatePkcePair(random: _random);
    final state = generateOAuthState(
      List<int>.generate(32, (_) => _random.nextInt(256)),
    );
    final selectedWorkspace = await storage.read(SecretKeys.selectedWorkspace);
    final kind = scopes.contains(EveScopes.corporationAssets)
        ? 'data'
        : 'login';
    await storage.write(
      SecretKeys.webPendingAuth,
      jsonEncode({
        'state': state,
        'verifier': pkce.verifier,
        'redirectUri': redirectUri,
        'clientId': clientId,
        'kind': kind,
        'workspaceId': selectedWorkspace,
      }),
    );
    final request = EveAuthorizationRequest(
      clientId: clientId,
      redirectUri: redirectUri,
      scopes: scopes,
      state: state,
      codeChallenge: pkce.challenge,
    );
    web.window.location.assign(request.toUri().toString());
    return Completer<EveTokenResponse>().future;
  }
}

class AppServices {
  AppServices._({
    required this.config,
    required this.storage,
    required this.host,
    required this.eveAuth,
    required this.initialProfile,
    required this.initialWorkspace,
    required this.startupMessage,
  });

  final AppConfig config;
  final SecretStore storage;
  final WebEveAuthService eveAuth;
  final HostApiClient host;
  final HostUserProfile? initialProfile;
  final WorkspaceAccess? initialWorkspace;
  final String? startupMessage;

  bool get isWeb => true;
  bool get isRemoteActive => false;
  RemoteHostProfile? get activeRemoteProfile => null;
  List<RemoteHostProfile> get remoteHostProfiles => const [];
  String get activeHostId => 'web';
  String get activeHostLabel => tr('在线服务器');
  String get hostModeLabel => tr('在线服务器');
  String get footerHostLabel => host.baseUri.origin;

  static Future<AppServices> bootstrap({AppConfig? configOverride}) async {
    final storage = SecretStore();
    final webConfig = await _readWebConfig();
    final clientId =
        configOverride?.eveClientId ??
        (webConfig?.clientId ?? const AppConfig().eveClientId);
    final redirectUri =
        configOverride?.eveRedirectUri ??
        webConfig?.redirectUri ??
        _defaultWebRedirect().toString();
    final apiBaseUrl = (webConfig?.apiBaseUrl ?? '').trim().isEmpty
        ? Uri.base.origin
        : webConfig!.apiBaseUrl.trim();
    final apiBase = Uri.tryParse(apiBaseUrl);
    final config = AppConfig(
      eveClientId: clientId,
      eveRedirectUri: redirectUri,
    );
    final eveAuth = WebEveAuthService(
      storage: storage,
      clientId: clientId,
      redirectUri: redirectUri,
    );

    HostSession? restored;
    final rawSession = await storage.read(SecretKeys.webHostSession);
    if (rawSession != null && rawSession.isNotEmpty) {
      try {
        restored = HostSession.fromJson(
          jsonDecode(rawSession) as Map<String, dynamic>,
        );
      } on Object {
        await storage.delete(SecretKeys.webHostSession);
      }
    }
    final host = HostApiClient(
      baseUri: apiBase != null && apiBase.hasScheme && apiBase.host.isNotEmpty
          ? apiBase
          : Uri.parse(Uri.base.origin),
      session: restored,
    );
    host.onSessionChanged = (session) {
      unawaited(_persistSession(storage, session));
    };

    String? startupMessage;
    HostUserProfile? initialProfile;
    WorkspaceAccess? initialWorkspace;

    final uri = Uri.base;
    final isCallback =
        uri.queryParameters.containsKey('code') ||
        uri.queryParameters.containsKey('error');
    if (isCallback) {
      final result = await _processCallback(
        host: host,
        storage: storage,
        uri: uri,
      );
      startupMessage = result.message;
      initialProfile = result.profile;
      initialWorkspace = result.workspace;
      try {
        web.window.history.replaceState(null, '', webBaseHref());
      } on Object {
        // Leave the URL alone if history rewriting is unavailable.
      }
    } else if (host.session != null) {
      try {
        final profile = await host.me();
        final preferred = await storage.read(SecretKeys.selectedWorkspace);
        final workspace = await _resolveWorkspaceFor(
          host,
          storage,
          profile,
          preferredId: preferred,
        );
        initialProfile = profile;
        initialWorkspace = workspace;
      } on HostApiException catch (error) {
        if (error.statusCode == 401 || error.code == 'unauthorized') {
          host.setSession(null);
        } else {
          startupMessage = error.message;
        }
      } on Object catch (error) {
        startupMessage = _describeWebError(error);
      }
    }

    return AppServices._(
      config: config,
      storage: storage,
      host: host,
      eveAuth: eveAuth,
      initialProfile: initialProfile,
      initialWorkspace: initialWorkspace,
      startupMessage: startupMessage,
    );
  }

  Future<WorkspaceAccess?> resolveWorkspace(
    HostUserProfile profile, {
    String? preferredId,
  }) async {
    final preferred =
        preferredId ?? await storage.read(SecretKeys.selectedWorkspace);
    return _resolveWorkspaceFor(host, storage, profile, preferredId: preferred);
  }

  Future<void> rememberWorkspace(String workspaceId) =>
      storage.write(SecretKeys.selectedWorkspace, workspaceId);

  Future<void> clearSelectedWorkspace() =>
      storage.delete(SecretKeys.selectedWorkspace);

  Future<HostSwitchResult> activateLocalHost() async =>
      HostSwitchResult(profile: initialProfile, workspace: initialWorkspace);

  Future<HostSwitchResult> activateRemoteHost(String profileId) async =>
      HostSwitchResult(profile: initialProfile, workspace: initialWorkspace);

  Future<void> dispose() async {
    host.close();
  }

  static Future<void> _persistSession(
    SecretStore storage,
    HostSession? session,
  ) async {
    if (session == null) {
      await storage.delete(SecretKeys.webHostSession);
    } else {
      await storage.write(
        SecretKeys.webHostSession,
        jsonEncode(session.toJson()),
      );
    }
  }

  static Future<WorkspaceAccess?> _resolveWorkspaceFor(
    HostApiClient host,
    SecretStore storage,
    HostUserProfile profile, {
    String? preferredId,
  }) async {
    if (profile.workspaces.isEmpty) {
      await storage.delete(SecretKeys.selectedWorkspace);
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
    final access = await host.getWorkspace(selected.id);
    await storage.write(SecretKeys.selectedWorkspace, selected.id);
    return access;
  }

  static Future<_CallbackOutcome> _processCallback({
    required HostApiClient host,
    required SecretStore storage,
    required Uri uri,
  }) async {
    Future<_CallbackOutcome> fail(String message) async {
      await storage.delete(SecretKeys.webPendingAuth);
      return _CallbackOutcome(message: message);
    }

    final rawError = uri.queryParameters['error'];
    final code = uri.queryParameters['code'];
    final state = uri.queryParameters['state'];
    if (rawError != null) {
      final description = uri.queryParameters['error_description'];
      return fail(trf('EVE 授权失败：{0}', [description ?? rawError]));
    }
    if (code == null || code.isEmpty || state == null || state.isEmpty) {
      return fail(tr('EVE 登录已取消'));
    }
    final pendingRaw = await storage.read(SecretKeys.webPendingAuth);
    if (pendingRaw == null || pendingRaw.isEmpty) {
      return fail(tr('EVE 登录请求已过期，请重新登录。'));
    }
    Map<String, dynamic> pending;
    try {
      pending = jsonDecode(pendingRaw) as Map<String, dynamic>;
    } on Object {
      return fail(tr('EVE 登录请求已过期，请重新登录。'));
    }
    if (pending['state'] != state) {
      return fail(tr('EVE 登录回调状态不匹配，请重试'));
    }
    final clientId = (pending['clientId'] as String?) ?? '';
    final redirectUri = (pending['redirectUri'] as String?) ?? '';
    final verifier = (pending['verifier'] as String?) ?? '';
    final kind = (pending['kind'] as String?) ?? 'login';
    if (clientId.isEmpty || redirectUri.isEmpty || verifier.isEmpty) {
      return fail(tr('EVE 登录请求已过期，请重新登录。'));
    }
    try {
      final client = EveOAuthClient();
      final token = await client.exchangeCode(
        clientId: clientId,
        code: code,
        codeVerifier: verifier,
        redirectUri: redirectUri,
      );
      await storage.delete(SecretKeys.webPendingAuth);
      if (kind == 'data') {
        if (host.session == null) {
          return _CallbackOutcome(message: tr('会话已失效，请重新登录。'));
        }
        final workspaceId =
            (pending['workspaceId'] as String?) ??
            await storage.read(SecretKeys.selectedWorkspace);
        if (workspaceId == null || workspaceId.isEmpty) {
          return _CallbackOutcome(message: tr('请先选择军团工作区。'));
        }
        await host.authorizeData(
          workspaceId: workspaceId,
          accessToken: token.accessToken,
          refreshToken: token.refreshToken,
        );
        final profile = await host.me();
        final workspace = await _resolveWorkspaceFor(
          host,
          storage,
          profile,
          preferredId: workspaceId,
        );
        await _persistSession(storage, host.session);
        if (workspace?.isAdmin == true) {
          try {
            await host.triggerSync(workspaceId);
          } on HostApiException {
            // The worker will retry; authorization itself succeeded.
          }
        }
        return _CallbackOutcome(profile: profile, workspace: workspace);
      }
      final login = await host.loginWithEve(token.accessToken);
      final profile = login.profile;
      await _persistSession(storage, host.session);
      final workspace = await _resolveWorkspaceFor(
        host,
        storage,
        profile,
        preferredId: await storage.read(SecretKeys.selectedWorkspace),
      );
      return _CallbackOutcome(profile: profile, workspace: workspace);
    } on Object catch (error) {
      await storage.delete(SecretKeys.webPendingAuth);
      return _CallbackOutcome(message: _describeWebError(error));
    }
  }
}

class _CallbackOutcome {
  const _CallbackOutcome({this.profile, this.workspace, this.message});

  final HostUserProfile? profile;
  final WorkspaceAccess? workspace;
  final String? message;
}

String _describeWebError(Object error) {
  if (error is EveAuthException) return error.message;
  if (error is EveSsoException) {
    return trf('EVE 授权失败：{0}', [error.message]);
  }
  if (error is HostApiException) {
    return switch (error.code) {
      'director_required' => tr('只有 EVE 中的 Director 或 CEO 角色可以创建军团工作区。'),
      'workspace_exists' => tr('这个军团已经创建过工作区了，请通过邀请码加入。'),
      'not_corporation_member' => tr('当前 EVE 角色不属于这个军团。'),
      'workspace_admin_required' => tr('需要工作区管理员权限。'),
      'module_not_visible' => tr('当前 EVE 游戏角色没有查看这项数据的权限。'),
      'missing_data_scope' => tr('EVE 授权缺少军团数据权限，请重新授权。'),
      'authorization_refresh_failed' => tr('EVE 数据授权已失效，请重新授权。'),
      'invite_used' => tr('邀请码已经被使用。'),
      'invite_expired' => tr('邀请码已过期。'),
      'invalid_refresh_token' || 'unauthorized' => tr('会话已失效，请重新登录。'),
      _ => error.message,
    };
  }
  return trf('操作没有完成：{0}', [error.runtimeType]);
}
