import 'dart:async';

import 'package:eve_client/eve_client.dart';
import 'package:eve_core/eve_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_services.dart';
import '../data/eve_auth_service.dart';
import '../data/ssh_host_connection.dart';
import '../l10n/l10n.dart';

final appServicesProvider = Provider<AppServices>(
  (ref) => throw StateError('AppServices must be overridden at startup'),
);

class SessionState {
  const SessionState({
    this.profile,
    this.workspace,
    this.busy = false,
    this.error,
  });

  final HostUserProfile? profile;
  final WorkspaceAccess? workspace;
  final bool busy;
  final String? error;

  bool get signedIn => profile != null;
  bool get hasWorkspace => workspace != null;

  SessionState copyWith({
    HostUserProfile? profile,
    Object? workspace = _unset,
    bool? busy,
    String? error,
    bool clearError = false,
  }) {
    return SessionState(
      profile: profile ?? this.profile,
      workspace: identical(workspace, _unset)
          ? this.workspace
          : workspace as WorkspaceAccess?,
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
    );
  }

  static const _unset = Object();
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

class SessionController extends Notifier<SessionState> {
  AppServices get _services => ref.read(appServicesProvider);

  @override
  SessionState build() {
    final services = ref.watch(appServicesProvider);
    return SessionState(
      profile: services.initialProfile,
      workspace: services.initialWorkspace,
      error: services.startupMessage,
    );
  }

  Future<bool> loginWithEve() {
    return _run(() async {
      final token = await _services.eveAuth.authorize(EveScopes.login);
      final result = await _services.host.loginWithEve(token.accessToken);
      final workspace = await _services.resolveWorkspace(result.profile);
      state = SessionState(profile: result.profile, workspace: workspace);
    });
  }

  Future<bool> createWorkspace() {
    return _run(() async {
      final created = await _services.host.createWorkspace();
      final profile = await _services.host.me();
      final workspace = await _services.resolveWorkspace(
        profile,
        preferredId: created.id,
      );
      state = SessionState(profile: profile, workspace: workspace);
    });
  }

  Future<bool> redeemInvite(String code) {
    return _run(() async {
      await _services.host.redeemInvite(code.trim());
      final profile = await _services.host.me();
      final workspace = await _services.resolveWorkspace(profile);
      state = SessionState(profile: profile, workspace: workspace);
    });
  }

  Future<bool> selectWorkspace(String workspaceId) {
    return _run(() async {
      final profile = state.profile;
      if (profile == null) return;
      final access = await _services.host.getWorkspace(workspaceId);
      await _services.rememberWorkspace(workspaceId);
      state = state.copyWith(workspace: access, busy: false, clearError: true);
    });
  }

  Future<bool> switchHost(String? remoteProfileId) {
    return _run(() async {
      final result = remoteProfileId == null
          ? await _services.activateLocalHost()
          : await _services.activateRemoteHost(remoteProfileId);
      state = SessionState(
        profile: result.profile,
        workspace: result.workspace,
      );
    });
  }

  Future<bool> refreshWorkspace() async {
    return _run(() async {
      final profile = await _services.host.me();
      final workspaceId = state.workspace?.id;
      final workspace = await _services.resolveWorkspace(
        profile,
        preferredId: workspaceId,
      );
      state = SessionState(profile: profile, workspace: workspace);
    });
  }

  Future<bool> authorizeData() {
    return _run(() async {
      final workspace = state.workspace;
      if (workspace == null) return;
      final token = await _services.eveAuth.authorize(EveScopes.data);
      await _services.host.authorizeData(
        workspaceId: workspace.id,
        accessToken: token.accessToken,
        refreshToken: token.refreshToken,
      );
      if (workspace.isAdmin) {
        try {
          await _services.host.triggerSync(workspace.id);
        } on HostApiException {
          // The worker will retry; authorization itself succeeded.
        }
      }
      state = state.copyWith(busy: false, clearError: true);
    });
  }

  Future<bool> triggerSync() {
    return _run(() async {
      final workspace = state.workspace;
      if (workspace == null) return;
      await _services.host.triggerSync(workspace.id);
      state = state.copyWith(busy: false, clearError: true);
    });
  }

  Future<bool> logout() async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      if (_services.host.session != null) {
        try {
          await _services.host.logout();
        } on Object {
          _services.host.setSession(null);
        }
      }
      await _services.clearSelectedWorkspace();
      state = const SessionState();
      return true;
    } on Object catch (error) {
      state = state.copyWith(busy: false, error: _describeError(error));
      return false;
    }
  }

  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await action();
      state = state.copyWith(busy: false, clearError: true);
      return true;
    } on Object catch (error) {
      state = state.copyWith(busy: false, error: _describeError(error));
      return false;
    }
  }
}

String _describeError(Object error) {
  if (error is EveAuthException) {
    return switch (error.code) {
      'not_configured' => tr('尚未配置 EVE_CLIENT_ID，请用 --dart-define 重新构建。'),
      'browser_cancelled' => tr('EVE 登录未完成，请重试。'),
      _ => error.message,
    };
  }
  if (error is EveSsoException) {
    return trf('EVE 授权失败：{0}', [error.message]);
  }
  if (error is SshHostKeyUnknownException) {
    return tr('这是首次连接该主机，需要确认主机指纹后再继续。');
  }
  if (error is SshHostKeyMismatchException) {
    return tr('主机指纹与已保存的不一致，连接已拒绝。请确认服务器是否更换了密钥。');
  }
  if (error is SshConnectionException) {
    return error.message;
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
