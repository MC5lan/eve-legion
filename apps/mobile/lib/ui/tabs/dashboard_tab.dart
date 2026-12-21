import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/alerts.dart';
import '../../core/utils/format.dart';
import '../../core/utils/structure_status.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/workspace_admin_screen.dart';
import '../screens/alerts_screen.dart';
import '../screens/structures_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class DashboardTab extends ConsumerWidget {
  const DashboardTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();

    var characterName = '指挥官';
    final profile = session.profile;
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
    final structuresAsync = ref.watch(structuresProvider);
    final alertsAsync = ref.watch(alertsProvider);
    final alerts = alertsAsync.asData?.value.alerts ?? const <HostAlert>[];
    var sourceSummary = '数据源由工作区管理员维护；你也可以授权自己的角色作为数据源。';
    if (authorizationsAsync != null) {
      sourceSummary = authorizationsAsync.when(
        data: (list) => list.isEmpty
            ? '还没有数据源。授予数据权限后，主机才会拉取军团数据。'
            : '已授权 ${list.length} 个数据源角色。',
        error: (error, stack) => '暂时无法读取数据源状态。',
        loading: () => '正在读取数据源状态…',
      );
    }

    return RefreshIndicator(
      onRefresh: () => refreshSessionAndWorkspace(context, ref),
      color: AppColors.accent,
      backgroundColor: AppColors.surfaceHigh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
        children: [
          const SectionLabel('COMMAND DECK'),
          const SizedBox(height: 7),
          Text(
            '欢迎回来，$characterName',
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 9),
          const Text(
            '这里会汇总你的军团工作区、同步状态和可见数据范围。',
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
                TickerBadge(ticker: workspace.ticker, size: 50),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        workspace.corporationName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${workspace.ticker} · ${workspace.name}',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          if (workspace.isAdmin)
                            const Pill(
                              label: '工作区管理员',
                              color: AppColors.secondary,
                              icon: Icons.admin_panel_settings_outlined,
                            ),
                          if (workspace.isCeo)
                            const Pill(
                              label: 'CEO',
                              color: AppColors.amber,
                              icon: Icons.workspace_premium_outlined,
                            ),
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
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 16),
            _AlertsSummaryCard(
              alerts: alerts,
              onOpen: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AlertsScreen()),
              ),
            ),
          ],
          const SizedBox(height: 16),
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
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '邀请新的管理员，查看每个成员的可见范围，并设置只针对单个模块的例外授权。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: session.busy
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
            const SizedBox(height: 16),
          ],
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.sync_rounded,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '军团数据同步',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '刷新',
                      onPressed: () => ref.invalidate(syncStatusProvider),
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  sourceSummary,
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
                    onPressed: session.busy
                        ? null
                        : () => authorizeWorkspaceData(context, ref),
                    icon: const Icon(Icons.verified_user_outlined),
                    label: Text(
                      workspace.isAdmin ? '授权军团数据（EVE 登录）' : '授权我的角色作为数据源',
                    ),
                  ),
                ),
                if (workspace.isAdmin) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: session.busy
                          ? null
                          : () => syncWorkspaceNow(context, ref),
                      icon: const Icon(Icons.cloud_sync_outlined),
                      label: const Text('立即同步'),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                const Text(
                  '数据权限由你的 EVE 角色决定，工作区管理员可以设置例外授权。',
                  style: TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 10.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SyncStatusPanel(
            statusAsync: ref.watch(syncStatusProvider),
            onRetry: () => ref.invalidate(syncStatusProvider),
          ),
          if (workspace.canView('structures')) ...[
            const SizedBox(height: 16),
            _StructuresSummaryCard(
              structuresAsync: structuresAsync,
              onOpen: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StructuresScreen(),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    SizedBox(width: 8),
                    Text(
                      '我的可见范围',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '默认跟随 EVE 游戏角色；例外授权可以覆盖某个模块的可见性。',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                if (workspace.effectiveModules.isEmpty)
                  const Text(
                    '当前没有可查看的军团数据。请检查角色是否仍在军团内，以及游戏内职位。',
                    style: TextStyle(
                      color: AppColors.amber,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final module in dataModuleOrder)
                        if (workspace.effectiveModules.contains(module))
                          Pill(
                            label: moduleLabel(module),
                            icon: _moduleIcon(module),
                          ),
                    ],
                  ),
                if (workspace.overrides.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    '例外授权：${workspace.overrides.entries.map((e) => '${moduleLabel(e.key)} ${e.value == 'allow' ? '允许' : '拒绝'}').join('，')}',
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

  IconData _moduleIcon(String module) => switch (module) {
    'members' => Icons.groups_outlined,
    'assets' => Icons.inventory_2_outlined,
    'wallets' => Icons.account_balance_wallet_outlined,
    'structures' => Icons.apartment_outlined,
    _ => Icons.check_circle_outline_rounded,
  };
}

class _SyncStatusPanel extends StatelessWidget {
  const _SyncStatusPanel({required this.statusAsync, required this.onRetry});

  final AsyncValue<List<SyncResourceStatus>> statusAsync;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.track_changes_rounded,
                size: 18,
                color: AppColors.accent,
              ),
              SizedBox(width: 8),
              Text(
                '同步状态',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 12),
          statusAsync.when(
            data: (items) {
              if (items.isEmpty) {
                return const Text(
                  '还没有同步记录。授权数据并点击“立即同步”后，这里会显示每个资源的结果。',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.55,
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(height: 22),
                    _SyncRow(item: items[i]),
                  ],
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (error, stack) => Row(
              children: [
                const Expanded(
                  child: Text(
                    '同步状态读取失败。',
                    style: TextStyle(color: AppColors.danger, fontSize: 12),
                  ),
                ),
                TextButton(onPressed: onRetry, child: const Text('重试')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncRow extends StatelessWidget {
  const _SyncRow({required this.item});

  final SyncResourceStatus item;

  @override
  Widget build(BuildContext context) {
    final isError = item.status == 'error';
    final color = isError
        ? AppColors.danger
        : item.status == 'synced'
        ? AppColors.success
        : AppColors.textMuted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      resourceLabel(item.resource),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    syncStatusLabel(item.status),
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '最近成功 ${formatRelative(item.lastSuccessAt)}',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                ),
              ),
              if (isError && item.lastErrorMessage != null) ...[
                const SizedBox(height: 4),
                Text(
                  item.lastErrorMessage!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 10.5,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StructuresSummaryCard extends StatelessWidget {
  const _StructuresSummaryCard({
    required this.structuresAsync,
    required this.onOpen,
  });

  final AsyncValue<List<HostStructure>> structuresAsync;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final structures = structuresAsync.asData?.value ?? const <HostStructure>[];
    var urgent = 0;
    var soon = 0;
    for (final structure in structures) {
      final severity = describeFuel(structure.fuelExpires).severity;
      if (severity == FuelSeverity.depleted ||
          severity == FuelSeverity.critical) {
        urgent++;
      } else if (severity == FuelSeverity.soon) {
        soon++;
      }
    }

    final Color color;
    final String title;
    final String detail;
    if (structuresAsync.isLoading && !structuresAsync.hasValue) {
      color = AppColors.textMuted;
      title = '正在读取建筑与燃料…';
      detail = '等待主机返回最新的建筑同步结果。';
    } else if (structuresAsync.hasError && structures.isEmpty) {
      color = AppColors.danger;
      title = '建筑状态读取失败';
      detail = '打开建筑页查看错误并重试。';
    } else if (structures.isEmpty) {
      color = AppColors.textMuted;
      title = '还没有同步到军团建筑';
      detail = '拥有 Station_Manager 或 Director 角色的数据源同步后会显示燃料状态。';
    } else if (urgent > 0) {
      color = AppColors.danger;
      title = '$urgent 座建筑燃料紧急或已耗尽';
      detail = '另有 $soon 座将在 7 天内耗尽。建议尽快补充燃料。';
    } else if (soon > 0) {
      color = AppColors.amber;
      title = '$soon 座建筑将在 7 天内耗尽燃料';
      detail = '当前没有已经耗尽或 24 小时内耗尽的建筑。';
    } else {
      color = AppColors.success;
      title = '全部建筑燃料充足';
      detail = '共 ${structures.length} 座建筑，当前没有 7 天内需要补充燃料的建筑。';
    }

    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.apartment_rounded,
                size: 18,
                color: AppColors.accent,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '建筑与燃料',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              if (structures.isNotEmpty)
                Text(
                  '${structures.length} 座',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.local_gas_station_outlined),
              label: const Text('查看建筑与燃料'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertsSummaryCard extends StatelessWidget {
  const _AlertsSummaryCard({required this.alerts, required this.onOpen});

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
      glowColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                critical > 0
                    ? Icons.warning_amber_rounded
                    : Icons.notifications_active_outlined,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '系统告警',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              Pill(
                label: critical > 0 ? '$critical 条紧急' : '${alerts.length} 条提醒',
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final alert in top) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: alert.severity == 'critical'
                          ? AppColors.danger
                          : AppColors.amber,
                      shape: BoxShape.circle,
                    ),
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
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
          ],
          if (alerts.length > top.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '还有 ${alerts.length - top.length} 条告警',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                ),
              ),
            ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.notifications_none_rounded),
              label: const Text('查看系统告警'),
            ),
          ),
        ],
      ),
    );
  }
}
