import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../l10n/language_controller.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/corp_directory_screen.dart';
import '../screens/host_manager_screen.dart';
import '../screens/structures_screen.dart';
import '../screens/workspace_admin_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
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

    var activeName = tr('EVE 角色');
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
      return trf('角色 {0}', [id]);
    }

    final canDirectory =
        workspace.canView('titles') || workspace.canView('divisions');
    final language = ref.watch(appLanguageProvider);

    final menu = <Widget>[
      if (workspace.isAdmin)
        _MenuRow(
          icon: Icons.manage_accounts_outlined,
          color: AppColors.secondary,
          title: tr('工作区管理'),
          subtitle: tr('邀请管理员、管理成员与设置模块级例外授权。'),
          onTap: room.busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WorkspaceAdminScreen(),
                  ),
                ),
        ),
      if (canDirectory)
        _MenuRow(
          icon: Icons.workspace_premium_outlined,
          color: AppColors.amber,
          title: tr('军团资料'),
          subtitle: tr('查看军团头衔定义，以及机库和钱包分栏名称。'),
          onTap: room.busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CorpDirectoryScreen(),
                  ),
                ),
        ),
      if (workspace.canView('structures'))
        _MenuRow(
          icon: Icons.apartment_outlined,
          color: AppColors.success,
          title: tr('建筑与燃料'),
          subtitle: tr('查看军团建筑、建筑状态以及燃料到期和预警。'),
          onTap: room.busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StructuresScreen(),
                  ),
                ),
        ),
      _MenuRow(
        icon: Icons.dns_outlined,
        color: AppColors.accent,
        title: tr('主机管理'),
        subtitle: remote != null ? tr('SSH 远程主机') : tr('本机嵌入主机'),
        onTap: room.busy
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const HostManagerScreen(),
                ),
              ),
      ),
    ];

    return SpaceBackdrop(
      child: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
        children: [
          Reveal(
            index: 0,
            child: Text(
              tr('我的'),
              style: Theme.of(context).textTheme.headlineLarge,
            ),
          ),
          const SizedBox(height: 1),
          Reveal(
            index: 1,
            child: Text(
              tr('当前身份、角色权限、数据源和主机状态。'),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            index: 2,
            child: GlassPanel(
              padding: const EdgeInsets.all(16),
              radius: 24,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.line, width: 0.8),
                    ),
                    child: EvePortrait(
                      characterId: workspace.activeCharacterId,
                      size: 62,
                      borderRadius: BorderRadius.circular(31),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('当前活跃角色'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          activeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          children: [
                            if (workspace.isAdmin)
                              Pill(
                                label: tr('工作区管理员'),
                                color: AppColors.secondary,
                              ),
                            if (workspace.isCeo)
                              const Pill(label: 'CEO', color: AppColors.amber),
                            if (workspace.gameRoles.isEmpty)
                              Pill(
                                label: tr('普通军团成员'),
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
          ),
          const SizedBox(height: 12),
          Reveal(
            index: 3,
            child: GlassPanel(
              padding: const EdgeInsets.all(14),
              radius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IconTile(
                        icon: Icons.translate_rounded,
                        color: AppColors.accent,
                        size: 32,
                        radius: 10,
                      ),
                      const SizedBox(width: 9),
                      Text(
                        tr('语言'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        language == AppLanguage.en ? 'English' : '简体中文',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppSegmented<AppLanguage>(
                    selected: language,
                    onChanged: (value) => ref
                        .read(appLanguageProvider.notifier)
                        .setLanguage(value),
                    segments: const [
                      AppSegment(value: AppLanguage.zh, label: '简体中文'),
                      AppSegment(value: AppLanguage.en, label: 'English'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            index: 4,
            child: GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              radius: 22,
              child: Column(
                children: [
                  for (var i = 0; i < menu.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 46),
                    menu[i],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            index: 5,
            child: GlassPanel(
              padding: const EdgeInsets.all(14),
              radius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IconTile(
                        icon: Icons.hub_outlined,
                        color: AppColors.secondary,
                        size: 32,
                        radius: 10,
                      ),
                      const SizedBox(width: 9),
                      Text(
                        tr('数据源'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      if (authzAsync != null && authzAsync.hasValue)
                        Text(
                          trf('{0} 个数据权限', [
                            authzAsync.asData!.value.fold<int>(
                              0,
                              (sum, auth) => sum + auth.scopes.length,
                            ),
                          ]),
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    workspace.isAdmin
                        ? tr('管理团队的 EVE 数据授权；授权 token 只保存在主机内核并加密存储。')
                        : tr('数据源由工作区管理员维护；你也可以用自己的 EVE 角色授权数据。可见范围跟随游戏角色。'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: room.busy
                              ? null
                              : () => authorizeWorkspaceData(context, ref),
                          icon: const Icon(
                            Icons.verified_user_outlined,
                            size: 17,
                          ),
                          label: Text(
                            tr('授权 EVE 数据'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (workspace.isAdmin) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                            ),
                            onPressed: room.busy
                                ? null
                                : () => syncWorkspaceNow(context, ref),
                            icon: const Icon(
                              Icons.cloud_sync_outlined,
                              size: 17,
                            ),
                            label: Text(
                              tr('立即同步'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (workspace.isAdmin && authzAsync != null) ...[
                    const SizedBox(height: 6),
                    authzAsync.when(
                      data: (authorizations) {
                        if (authorizations.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              tr('还没有数据源授权。'),
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 12,
                              ),
                            ),
                          );
                        }
                        return Column(
                          children: [
                            for (var i = 0; i < authorizations.length; i++) ...[
                              if (i > 0) const Divider(height: 1, indent: 42),
                              _AuthorizationRow(
                                authorization: authorizations[i],
                                characterName: characterName(
                                  authorizations[i].characterId,
                                ),
                                onRevoke: () => _revokeAuthorization(
                                  context,
                                  ref,
                                  authorizations[i],
                                  characterName(authorizations[i].characterId),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                      loading: () => const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                      error: (error, stack) => Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          tr('暂时无法读取数据源列表。'),
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            index: 6,
            child: GlassPanel(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              radius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const IconTile(
                        icon: Icons.dns_outlined,
                        color: AppColors.accent,
                        size: 32,
                        radius: 10,
                      ),
                      const SizedBox(width: 9),
                      Text(
                        tr('主机'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  if (remote != null) ...[
                    _InfoRow(label: tr('运行位置'), value: tr('SSH 远程主机')),
                    _InfoRow(label: tr('主机名称'), value: remote.displayName),
                    _InfoRow(
                      label: tr('SSH 连接'),
                      value:
                          '${remote.username}@${remote.host}:${remote.sshPort}',
                    ),
                    _InfoRow(
                      label: tr('转发目标'),
                      value: '127.0.0.1:${remote.remoteApiPort}',
                    ),
                  ] else ...[
                    _InfoRow(label: tr('运行位置'), value: tr('本机嵌入主机')),
                    _InfoRow(
                      label: tr('回环地址'),
                      value: '127.0.0.1:${services.localHostInfo.port}',
                    ),
                  ],
                  _InfoRow(
                    label: tr('EVE 应用'),
                    value: services.config.hasEveClientId
                        ? tr('已配置')
                        : tr('未配置'),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    remote != null
                        ? tr(
                            'SSH 只提供连接隧道；EVE 登录、数据权限和同步仍由远程主机校验。退出登录只清除本机保存的远程会话。',
                          )
                        : tr(
                            'EVE 数据授权由主机内核加密保存；本机同步数据位于 App 沙盒。退出登录只清除会话，不删除本机工作区数据。',
                          ),
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            index: 7,
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: room.busy
                        ? null
                        : () => refreshSessionAndWorkspace(context, ref),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      tr('刷新角色与权限'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFF1F0),
                      foregroundColor: AppColors.danger,
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: room.busy ? null : () => _logout(context, ref),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: Text(
                      tr('退出登录'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'EVE Legion ${AppConfig.appVersion}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ],
      ),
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
        title: Text(tr('撤销数据源？')),
        content: Text(trf('撤销 {0} 的 EVE 数据授权后，主机将不能再使用这个角色同步军团数据。', [name])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('撤销')),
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
          .showSnackBar(SnackBar(content: Text(tr('数据源授权已撤销。'))));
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
        title: Text(tr('退出登录？')),
        content: Text(
          remoteActive
              ? tr('将清除本机保存的远程会话；远程主机上的工作区、数据和同步任务不受影响。')
              : tr('将清除当前主机会话，但保留本机工作区和同步数据。'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('退出')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(sessionControllerProvider.notifier).logout();
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      highlightColor: const Color(0x0A000000),
      splashColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 34, radius: 10),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          EvePortrait(
            characterId: authorization.characterId,
            size: 32,
            borderRadius: BorderRadius.circular(16),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  characterName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  trf('{0} 个数据权限 · {1}', [
                    authorization.scopes.length,
                    authorization.status,
                  ]),
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onRevoke,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            color: AppColors.danger,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFFFF1F0),
              minimumSize: const Size(34, 34),
              padding: EdgeInsets.zero,
            ),
            tooltip: tr('撤销'),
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
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
