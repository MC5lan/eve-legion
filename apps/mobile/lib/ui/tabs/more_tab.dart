import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/corp_directory_screen.dart';
import '../screens/host_manager_screen.dart';
import '../screens/structures_screen.dart';
import '../screens/workspace_admin_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class MoreTab extends ConsumerWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(sessionControllerProvider);
    final workspace = room.workspace;
    final profile = room.profile;
    final services = ref.watch(appServicesProvider);
    final remote = services.activeRemoteProfile;
    if (workspace == null || profile == null) return const SizedBox.shrink();

    var activeName = 'EVE 角色';
    for (final character in profile.characters) {
      if (character.characterId == workspace.activeCharacterId) {
        activeName = character.name;
        break;
      }
    }

    final authzAsync = workspace.isAdmin
        ? ref.watch(authorizationsProvider)
        : null;

    String characterName(String id) {
      for (final character in profile.characters) {
        if (character.characterId == id) return character.name;
      }
      return '角色 $id';
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
      children: [
        const SectionLabel('PROFILE'),
        const SizedBox(height: 7),
        const Text(
          '我的',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          '当前身份、角色权限、数据源和主机状态。',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        GlassPanel(
          glowColor: AppColors.secondary,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.secondary.withValues(alpha: 0.12),
                  border: Border.all(
                    color: AppColors.secondary.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  activeName.isEmpty ? '?' : activeName[0].toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: AppColors.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '当前活跃角色',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      activeName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        if (workspace.isAdmin)
                          const Pill(
                            label: '工作区管理员',
                            color: AppColors.secondary,
                          ),
                        if (workspace.isCeo)
                          const Pill(label: 'CEO', color: AppColors.amber),
                        if (workspace.gameRoles.isEmpty)
                          const Pill(
                            label: '普通军团成员',
                            color: AppColors.textMuted,
                          )
                        else
                          for (final role in workspace.gameRoles)
                            Pill(label: role),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (workspace.isAdmin) ...[
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.manage_accounts_outlined,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    SizedBox(width: 8),
                    Text(
                      '工作区管理',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '邀请管理员、管理成员与设置模块级例外授权。',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: room.busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const WorkspaceAdminScreen(),
                            ),
                          ),
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('成员、邀请与权限'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (workspace.canView('titles') || workspace.canView('divisions')) ...[
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.workspace_premium_outlined,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    SizedBox(width: 8),
                    Text(
                      '军团资料',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '查看军团头衔定义，以及机库和钱包分栏名称。',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: room.busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CorpDirectoryScreen(),
                            ),
                          ),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('头衔与分栏'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (workspace.canView('structures')) ...[
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.apartment_rounded,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    SizedBox(width: 8),
                    Text(
                      '建筑与燃料',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '查看军团建筑、建筑状态以及燃料到期和预警。',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: room.busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const StructuresScreen(),
                            ),
                          ),
                    icon: const Icon(Icons.local_gas_station_outlined),
                    label: const Text('查看建筑与燃料'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.apartment_rounded,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  SizedBox(width: 8),
                  Text(
                    '军团工作区',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TickerBadge(ticker: workspace.ticker, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          workspace.corporationName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${workspace.ticker} · ${workspace.name}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.hub_outlined, size: 18, color: AppColors.accent),
                  SizedBox(width: 8),
                  Text(
                    '数据源',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                workspace.isAdmin
                    ? '管理团队的 EVE 数据授权；授权 token 只保存在主机内核并加密存储。'
                    : '数据源由工作区管理员维护；你也可以用自己的 EVE 角色授权数据。可见范围跟随游戏角色。',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: room.busy
                      ? null
                      : () => authorizeWorkspaceData(context, ref),
                  icon: const Icon(Icons.verified_user_outlined),
                  label: const Text('授权 EVE 数据'),
                ),
              ),
              if (workspace.isAdmin) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: room.busy
                        ? null
                        : () => syncWorkspaceNow(context, ref),
                    icon: const Icon(Icons.cloud_sync_outlined),
                    label: const Text('立即同步'),
                  ),
                ),
                const SizedBox(height: 14),
                if (authzAsync != null)
                  authzAsync.when(
                    data: (authorizations) {
                      if (authorizations.isEmpty) {
                        return const Text(
                          '还没有数据源授权。',
                          style: TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 11.5,
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final auth in authorizations)
                            _AuthorizationRow(
                              authorization: auth,
                              characterName: characterName(auth.characterId),
                              onRevoke: () => _revokeAuthorization(
                                context,
                                ref,
                                auth,
                                characterName(auth.characterId),
                              ),
                            ),
                        ],
                      );
                    },
                    loading: () => const LinearProgressIndicator(minHeight: 2),
                    error: (error, stack) => const Text(
                      '暂时无法读取数据源列表。',
                      style: TextStyle(color: AppColors.danger, fontSize: 11.5),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.dns_outlined, size: 18, color: AppColors.accent),
                  SizedBox(width: 8),
                  Text(
                    '主机',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (remote != null) ...[
                const _InfoRow(label: '运行位置', value: 'SSH 远程主机'),
                _InfoRow(label: '主机名称', value: remote.displayName),
                _InfoRow(
                  label: 'SSH 连接',
                  value: '${remote.username}@${remote.host}:${remote.sshPort}',
                ),
                _InfoRow(
                  label: '转发目标',
                  value: '127.0.0.1:${remote.remoteApiPort}',
                ),
              ] else ...[
                const _InfoRow(label: '运行位置', value: '本机嵌入主机'),
                _InfoRow(
                  label: '回环地址',
                  value: '127.0.0.1:${services.localHostInfo.port}',
                ),
              ],
              _InfoRow(
                label: 'EVE 应用',
                value: services.config.hasEveClientId ? '已配置' : '未配置',
              ),
              const SizedBox(height: 6),
              Text(
                remote != null
                    ? 'SSH 只提供连接隧道；EVE 登录、数据权限和同步仍由远程主机校验。退出登录只清除本机保存的远程会话。'
                    : 'EVE 数据授权由主机内核加密保存；本机同步数据位于 App 沙盒。退出登录只清除会话，不删除本机工作区数据。',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: room.busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const HostManagerScreen(),
                    ),
                  ),
            icon: const Icon(Icons.dns_outlined),
            label: const Text('主机管理'),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: room.busy
                ? null
                : () => refreshSessionAndWorkspace(context, ref),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('刷新角色与权限'),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: BorderSide(color: AppColors.danger.withValues(alpha: 0.35)),
            ),
            onPressed: room.busy ? null : () => _logout(context, ref),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('退出登录'),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'EVE Legion ${AppConfig.appVersion}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textFaint,
            fontSize: 10,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  Future<void> _revokeAuthorization(
    BuildContext context,
    WidgetRef ref,
    HostAuthorization authorization,
    String name,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('撤销数据源？'),
        content: Text('撤销 $name 的 EVE 数据授权后，主机将不能再使用这个角色同步军团数据。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('撤销'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    try {
      await ref
          .read(appServicesProvider)
          .host
          .revokeAuthorization(
            workspaceId: workspace.id,
            authorizationId: authorization.id,
          );
      if (!context.mounted) return;
      ref.invalidate(authorizationsProvider);
      ref.invalidate(syncStatusProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('数据源授权已撤销。')));
    } on HostApiException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final remoteActive = ref.read(appServicesProvider).isRemoteActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录？'),
        content: Text(
          remoteActive
              ? '将清除本机保存的远程会话；远程主机上的工作区、数据和同步任务不受影响。'
              : '将清除当前主机会话，但保留本机工作区和同步数据。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(sessionControllerProvider.notifier).logout();
  }
}

class _AuthorizationRow extends StatelessWidget {
  const _AuthorizationRow({
    required this.authorization,
    required this.characterName,
    required this.onRevoke,
  });

  final HostAuthorization authorization;
  final String characterName;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          const Icon(
            Icons.verified_rounded,
            size: 16,
            color: AppColors.success,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  characterName,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${authorization.scopes.length} 个数据权限 · ${authorization.status}',
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onRevoke,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            color: AppColors.textMuted,
            tooltip: '撤销',
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
