import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/alerts.dart';
import '../../core/utils/format.dart';
import '../../core/utils/structure_status.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/alerts_screen.dart';
import '../screens/corp_directory_screen.dart';
import '../screens/structures_screen.dart';
import '../screens/workspace_admin_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class DashboardTab extends ConsumerWidget {
  const DashboardTab({super.key, this.onNavigate});

  /// Switches the root tab (0 dashboard, 1 members, 2 assets, 3 finance,
  /// 4 profile).
  final ValueChanged<int>? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();

    final profile = session.profile;
    var characterName = tr('指挥官');
    if (profile != null) {
      for (final character in profile.characters) {
        if (character.characterId == workspace.activeCharacterId) {
          characterName = character.name;
          break;
        }
      }
    }

    final authorizationsAsync = workspace.isAdmin
        ? ref.watch(authorizationsProvider)
        : null;
    final syncAsync = ref.watch(syncStatusProvider);
    final structuresAsync = ref.watch(structuresProvider);
    final alertsAsync = ref.watch(alertsProvider);
    final membersAsync = ref.watch(membersProvider);
    final walletsAsync = ref.watch(walletsProvider);
    final assetAsync = ref.watch(assetSummaryProvider);

    final alerts = alertsAsync.asData?.value.alerts ?? const <HostAlert>[];
    final structures = structuresAsync.asData?.value ?? const <HostStructure>[];
    final members = membersAsync.asData?.value ?? const <HostMember>[];
    final wallets = walletsAsync.asData?.value ?? const <HostWallet>[];

    final hasAuthorization = authorizationsAsync?.asData?.value.isNotEmpty;
    final authorizationsKnown =
        authorizationsAsync == null || authorizationsAsync.hasValue;

    var walletTotal = 0.0;
    for (final wallet in wallets) {
      walletTotal += double.tryParse(wallet.balance) ?? 0;
    }
    final assetPage = assetAsync.asData?.value;

    var urgentStructures = 0;
    var soonStructures = 0;
    for (final structure in structures) {
      final severity = describeFuel(structure.fuelExpires).severity;
      if (severity == FuelSeverity.depleted ||
          severity == FuelSeverity.critical) {
        urgentStructures++;
      } else if (severity == FuelSeverity.soon) {
        soonStructures++;
      }
    }

    return RefreshIndicator(
      onRefresh: () => refreshSessionAndWorkspace(context, ref),
      color: AppColors.accent,
      backgroundColor: AppColors.surfaceHigh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('指挥舱'),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trf('欢迎回来，{0}', [characterName]),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (workspace.isCeo)
                const Pill(
                  label: 'CEO',
                  color: AppColors.amber,
                  icon: Icons.workspace_premium_outlined,
                )
              else if (workspace.isAdmin)
                Pill(
                  label: tr('工作区管理员'),
                  color: AppColors.secondary,
                  icon: Icons.admin_panel_settings_outlined,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: tr('军团钱包余额合计'),
                  value: workspace.canView('wallets') && wallets.isNotEmpty
                      ? formatIsk(walletTotal.toString())
                      : '—',
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.amber,
                  onTap: workspace.canView('wallets') && onNavigate != null
                      ? () => onNavigate!(3)
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: tr('预估资产价值'),
                  value: assetPage == null
                      ? '—'
                      : formatIsk(assetPage.estimatedValue.toString()),
                  icon: Icons.inventory_2_outlined,
                  color: AppColors.accent,
                  onTap: workspace.canView('assets') && onNavigate != null
                      ? () => onNavigate!(2)
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: tr('军团成员'),
                  value: members.isEmpty ? '—' : '${members.length}',
                  icon: Icons.groups_outlined,
                  color: AppColors.secondary,
                  onTap: workspace.canView('members') && onNavigate != null
                      ? () => onNavigate!(1)
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: tr('建筑总数'),
                  value: structures.isEmpty ? '—' : '${structures.length}',
                  icon: Icons.apartment_outlined,
                  color: urgentStructures > 0
                      ? AppColors.danger
                      : AppColors.success,
                  hint: structures.isEmpty
                      ? null
                      : urgentStructures > 0
                      ? trf('{0} 条紧急', [urgentStructures])
                      : soonStructures > 0
                      ? trf('{0} 座建筑将在 7 天内耗尽燃料', [soonStructures])
                      : tr('燃料充足'),
                  onTap: workspace.canView('structures')
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const StructuresScreen(),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ),
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            _AlertsCard(
              alerts: alerts,
              onOpen: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AlertsScreen()),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (workspace.isAdmin &&
              authorizationsKnown &&
              hasAuthorization == false) ...[
            _AuthorizeCard(
              busy: session.busy,
              onAuthorize: () => authorizeWorkspaceData(context, ref),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: session.busy
                      ? null
                      : () => syncWorkspaceNow(context, ref),
                  icon: const Icon(Icons.cloud_sync_outlined, size: 18),
                  label: Text(tr('立即同步')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: session.busy
                      ? null
                      : () => authorizeWorkspaceData(context, ref),
                  icon: const Icon(Icons.verified_user_outlined, size: 18),
                  label: Text(
                    workspace.isAdmin
                        ? tr('授权军团数据（EVE 登录）')
                        : tr('授权我的角色作为数据源'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            authorizationsAsync == null
                ? tr('数据源由工作区管理员维护；你也可以授权自己的角色作为数据源。')
                : authorizationsAsync.when(
                    data: (list) => list.isEmpty
                        ? tr('还没有数据源。授予数据权限后，主机才会拉取军团数据。')
                        : trf('已授权 {0} 个数据源角色。', [list.length]),
                    error: (error, stack) => tr('暂时无法读取数据源状态。'),
                    loading: () => tr('正在读取数据源状态…'),
                  ),
            style: const TextStyle(
              color: AppColors.textFaint,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          _SyncStatusPanel(
            statusAsync: syncAsync,
            onRetry: () => ref.invalidate(syncStatusProvider),
          ),
          if (workspace.canView('structures')) ...[
            const SizedBox(height: 12),
            _StructuresCard(
              count: structures.length,
              urgent: urgentStructures,
              soon: soonStructures,
              loading: structuresAsync.isLoading && !structuresAsync.hasValue,
              error: structuresAsync.hasError && structures.isEmpty,
              onOpen: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StructuresScreen(),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _QuickLinks(
            workspace: workspace,
            onNavigate: onNavigate,
            onOpenDirectory: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CorpDirectoryScreen(),
              ),
            ),
            onOpenAlerts: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AlertsScreen()),
            ),
          ),
          const SizedBox(height: 12),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.visibility_outlined,
                      size: 17,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tr('我的可见范围'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (workspace.effectiveModules.isEmpty)
                  Text(
                    tr('当前没有可查看的军团数据。请检查角色是否仍在军团内，以及游戏内职位。'),
                    style: const TextStyle(
                      color: AppColors.amber,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final module in dataModuleOrder)
                        if (workspace.effectiveModules.contains(module))
                          Pill(label: moduleLabel(module)),
                    ],
                  ),
                if (workspace.overrides.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    trf('例外授权：{0}', [
                      workspace.overrides.entries
                          .map(
                            (e) =>
                                '${moduleLabel(e.key)} ${e.value == 'allow' ? tr('允许') : tr('拒绝')}',
                          )
                          .join('，'),
                    ]),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.hint,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 14, color: color),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (hint != null) ...[
                const SizedBox(height: 3),
                Text(
                  hint!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color == AppColors.success
                        ? AppColors.textMuted
                        : color,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthorizeCard extends StatelessWidget {
  const _AuthorizeCard({required this.busy, required this.onAuthorize});

  final bool busy;
  final VoidCallback onAuthorize;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      glowColor: AppColors.amber,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            color: AppColors.amber,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('尚未授权军团数据'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  tr('管理员需要授权一个拥有军团数据权限的 EVE 角色，主机才能开始同步。'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: busy ? null : onAuthorize,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(tr('授权 EVE 数据')),
          ),
        ],
      ),
    );
  }
}

class _AlertsCard extends StatelessWidget {
  const _AlertsCard({required this.alerts, required this.onOpen});

  final List<HostAlert> alerts;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final critical = alerts
        .where((alert) => alert.severity == 'critical')
        .length;
    final color = critical > 0 ? AppColors.danger : AppColors.amber;
    final top = alerts.take(2).toList();
    return GlassPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                critical > 0
                    ? Icons.warning_amber_rounded
                    : Icons.notifications_none_rounded,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('系统告警'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              Pill(
                label: critical > 0
                    ? trf('{0} 条紧急', [critical])
                    : trf('{0} 条提醒', [alerts.length]),
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final alert in top)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: alert.severity == 'critical'
                          ? AppColors.danger
                          : AppColors.amber,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      alertTitle(alert),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onOpen,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(tr('查看系统告警')),
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncStatusPanel extends StatelessWidget {
  const _SyncStatusPanel({required this.statusAsync, required this.onRetry});

  final AsyncValue<List<SyncResourceStatus>> statusAsync;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.sync_rounded,
                size: 17,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('同步状态'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr('刷新'),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 4),
          statusAsync.when(
            data: (items) {
              if (items.isEmpty) {
                return Text(
                  tr('还没有同步记录。授权数据并点击“立即同步”后，这里会显示每个资源的结果。'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < items.length; i++)
                    _SyncRow(item: items[i], showDivider: i > 0),
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (error, stack) => Row(
              children: [
                Expanded(
                  child: Text(
                    tr('同步状态读取失败。'),
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 12,
                    ),
                  ),
                ),
                TextButton(onPressed: onRetry, child: Text(tr('重试'))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncRow extends StatelessWidget {
  const _SyncRow({required this.item, required this.showDivider});

  final SyncResourceStatus item;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final isError = item.status == 'error';
    final color = isError
        ? AppColors.danger
        : item.status == 'synced'
        ? AppColors.success
        : AppColors.textMuted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showDivider) const Divider(height: 16),
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                resourceLabel(item.resource),
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 12.5,
                ),
              ),
            ),
            Text(
              syncStatusLabel(item.status),
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatRelative(item.lastSuccessAt),
              style: const TextStyle(
                color: AppColors.textFaint,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
        if (isError && item.lastErrorMessage != null)
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 3),
            child: Text(
              item.lastErrorMessage!,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 10.5,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}

class _StructuresCard extends StatelessWidget {
  const _StructuresCard({
    required this.count,
    required this.urgent,
    required this.soon,
    required this.loading,
    required this.error,
    required this.onOpen,
  });

  final int count;
  final int urgent;
  final int soon;
  final bool loading;
  final bool error;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final Color color;
    final String title;
    if (loading) {
      color = AppColors.textMuted;
      title = tr('正在读取建筑与燃料…');
    } else if (error) {
      color = AppColors.danger;
      title = tr('建筑状态读取失败');
    } else if (count == 0) {
      color = AppColors.textMuted;
      title = tr('还没有同步到军团建筑');
    } else if (urgent > 0) {
      color = AppColors.danger;
      title = trf('{0} 座建筑燃料紧急或已耗尽', [urgent]);
    } else if (soon > 0) {
      color = AppColors.amber;
      title = trf('{0} 座建筑将在 7 天内耗尽燃料', [soon]);
    } else {
      color = AppColors.success;
      title = tr('全部建筑燃料充足');
    }

    return GlassPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.local_gas_station_outlined, size: 17, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('建筑与燃料'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpen,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                  ),
                  child: Text(tr('查看建筑与燃料')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickLinks extends StatelessWidget {
  const _QuickLinks({
    required this.workspace,
    required this.onNavigate,
    required this.onOpenDirectory,
    required this.onOpenAlerts,
  });

  final WorkspaceAccess workspace;
  final ValueChanged<int>? onNavigate;
  final VoidCallback onOpenDirectory;
  final VoidCallback onOpenAlerts;

  @override
  Widget build(BuildContext context) {
    final canDirectory =
        workspace.canView('titles') || workspace.canView('divisions');
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (workspace.isAdmin)
          _QuickLink(
            icon: Icons.manage_accounts_outlined,
            label: tr('成员、邀请与权限'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const WorkspaceAdminScreen(),
              ),
            ),
          ),
        if (canDirectory)
          _QuickLink(
            icon: Icons.workspace_premium_outlined,
            label: tr('头衔与分栏'),
            onTap: onOpenDirectory,
          ),
        if (workspace.canView('structures'))
          _QuickLink(
            icon: Icons.apartment_outlined,
            label: tr('建筑与燃料'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const StructuresScreen()),
            ),
          ),
        _QuickLink(
          icon: Icons.notifications_none_rounded,
          label: tr('系统告警'),
          onTap: onOpenAlerts,
        ),
      ],
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
