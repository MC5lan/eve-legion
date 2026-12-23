import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../l10n/language_controller.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../desktop/desktop_pages.dart';
import '../screens/corp_directory_screen.dart';
import '../screens/data_sources_screen.dart';
import '../screens/host_manager_screen_web.dart'
    if (dart.library.io) '../screens/host_manager_screen.dart';
import '../screens/structures_screen.dart';
import '../screens/workspace_admin_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

/// Profile/settings overview on one screen; data sources and host settings
/// open in their own secondary windows.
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
    if (AppLayout.isDesktop(context)) {
      return const DesktopMoreTab();
    }

    var activeName = tr('EVE 角色');
    for (final character in profile.characters) {
      if (character.characterId == workspace.activeCharacterId) {
        activeName = character.name;
        break;
      }
    }

    final canDirectory =
        workspace.canView('titles') || workspace.canView('divisions');
    final language = ref.watch(appLanguageProvider);
    final roles = workspace.gameRoles.toList()..sort();
    final visibleRoles = [
      if (workspace.isAdmin) tr('工作区管理员'),
      if (workspace.isCeo) 'CEO',
      ...roles,
    ];
    final shownRoles = visibleRoles.take(4).toList();
    final extraRoles = visibleRoles.length - shownRoles.length;
    final authzCount = workspace.isAdmin
        ? ref
              .watch(authorizationsProvider)
              .asData
              ?.value
              .fold<int>(0, (sum, auth) => sum + auth.scopes.length)
        : null;

    final menu = <Widget>[
      if (workspace.isAdmin)
        _MenuRow(
          icon: Icons.manage_accounts_outlined,
          color: AppColors.secondary,
          title: tr('工作区管理'),
          subtitle: tr('邀请管理员、成员与例外授权'),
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
          subtitle: tr('头衔定义、机库与钱包分栏'),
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
          subtitle: tr('建筑状态与燃料到期预警'),
          onTap: room.busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StructuresScreen(),
                  ),
                ),
        ),
      _MenuRow(
        icon: Icons.hub_outlined,
        color: AppColors.secondary,
        title: tr('数据源'),
        subtitle: authzCount == null
            ? tr('授权我的角色作为数据源')
            : trf('{0} 个数据权限', [authzCount]),
        onTap: room.busy
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DataSourcesScreen(),
                ),
              ),
      ),
      if (!services.isWeb)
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
      child: FixedTabBody(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Reveal(
              index: 0,
              child: Text(
                tr('我的'),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
            ),
            Reveal(
              index: 1,
              child: Text(
                tr('当前身份、角色权限、语言与主机入口。'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(height: 9),
            Reveal(
              index: 2,
              child: GlassPanel(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                radius: 20,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.line, width: 0.8),
                      ),
                      child: EvePortrait(
                        characterId: workspace.activeCharacterId,
                        size: 50,
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('当前活跃角色'),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                          Text(
                            activeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              for (final role in shownRoles)
                                Pill(
                                  label: role,
                                  color: role == 'CEO' || role == 'Director'
                                      ? AppColors.amber
                                      : AppColors.secondary,
                                ),
                              if (extraRoles > 0)
                                Pill(
                                  label: '+$extraRoles',
                                  color: AppColors.textMuted,
                                  dimmed: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 9),
            Reveal(
              index: 3,
              child: GlassPanel(
                padding: const EdgeInsets.fromLTRB(11, 7, 8, 7),
                radius: 16,
                child: Row(
                  children: [
                    const IconTile(
                      icon: Icons.translate_rounded,
                      color: AppColors.accent,
                      size: 28,
                      radius: 8,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('语言'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 138,
                      child: AppSegmented<AppLanguage>(
                        height: 32,
                        fontSize: 12,
                        selected: language,
                        onChanged: (value) => ref
                            .read(appLanguageProvider.notifier)
                            .setLanguage(value),
                        segments: const [
                          AppSegment(value: AppLanguage.zh, label: '中文'),
                          AppSegment(value: AppLanguage.en, label: 'EN'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 9),
            Reveal(
              index: 4,
              child: GlassPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 1,
                ),
                radius: 18,
                child: Column(
                  children: [
                    for (var i = 0; i < menu.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 38),
                      menu[i],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 9),
            Reveal(
              index: 5,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: room.busy
                          ? null
                          : () => refreshSessionAndWorkspace(context, ref),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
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
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: room.busy ? null : () => _logout(context, ref),
                      icon: const Icon(Icons.logout_rounded, size: 17),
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
            const SizedBox(height: 7),
            Text(
              'EVE Legion ${AppConfig.appVersion}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textFaint, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final services = ref.read(appServicesProvider);
    final remoteActive = services.isRemoteActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('退出登录？')),
        content: Text(
          services.isWeb
              ? tr('将退出当前在线会话并清除浏览器保存的登录状态；服务器上的工作区、数据和同步任务不受影响。')
              : remoteActive
              ? tr('将清除本机保存的远程会话；远程主机上的工作区和数据不受影响，同步任务继续运行。')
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
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 28, radius: 8),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.15,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}
