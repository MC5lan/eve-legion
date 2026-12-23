import 'package:eve_client/eve_client.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/structure_status.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../desktop/desktop_pages.dart';
import '../screens/alerts_screen.dart';
import '../screens/corp_directory_screen.dart';
import '../screens/structures_screen.dart';
import '../screens/workspace_admin_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

/// Command deck overview. Everything is visible on one screen without
/// scrolling; detailed lists open in dedicated secondary windows.
class DashboardTab extends ConsumerWidget {
  const DashboardTab({super.key, this.onNavigate});

  final ValueChanged<int>? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (AppLayout.isDesktop(context)) {
      return DesktopDashboardTab(onNavigate: onNavigate);
    }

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
    final groupsAsync = ref.watch(assetGroupsProvider);

    final alerts = alertsAsync.asData?.value.alerts ?? const <HostAlert>[];
    final structures = structuresAsync.asData?.value ?? const <HostStructure>[];
    final members = membersAsync.asData?.value ?? const <HostMember>[];
    final wallets = walletsAsync.asData?.value ?? const <HostWallet>[];
    final syncItems = syncAsync.asData?.value ?? const <SyncResourceStatus>[];
    final groups = groupsAsync.asData?.value;

    final hasAuthorization = authorizationsAsync?.asData?.value.isNotEmpty;
    final authorizationsKnown =
        authorizationsAsync == null || authorizationsAsync.hasValue;

    var walletTotal = 0.0;
    for (final wallet in wallets) {
      walletTotal += double.tryParse(wallet.balance) ?? 0;
    }

    var activeMembers = 0;
    for (final member in members) {
      if (member.isActive) activeMembers++;
    }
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
    final syncErrors = syncItems.where((item) => item.status == 'error').length;
    final latestSync = syncItems
        .map((item) => item.lastSuccessAt)
        .whereType<DateTime>()
        .fold<DateTime?>(
          null,
          (latest, value) =>
              latest == null || value.isAfter(latest) ? value : latest,
        );
    final criticalAlerts = alerts
        .where((alert) => alert.severity == 'critical')
        .length;

    final canViewMembers = workspace.canView('members');
    final canViewWallets = workspace.canView('wallets');

    return SpaceBackdrop(
      child: FixedTabBody(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Reveal(
              index: 0,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('指挥舱'),
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          trf('欢迎回来，{0}', [characterName]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 14,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (workspace.isCeo)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Pill(
                        label: 'CEO',
                        color: AppColors.amber,
                        icon: Icons.workspace_premium_outlined,
                      ),
                    )
                  else if (workspace.isAdmin)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Pill(
                        label: tr('工作区管理员'),
                        color: AppColors.secondary,
                        icon: Icons.admin_panel_settings_outlined,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Reveal(
              index: 1,
              child: _HeroCard(
                groups: groups,
                walletTotal: walletTotal,
                hasWallet: canViewWallets && wallets.isNotEmpty,
                onTap: workspace.canView('assets') && onNavigate != null
                    ? () => onNavigate!(2)
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            Reveal(
              index: 2,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: session.busy
                              ? null
                              : () => syncWorkspaceNow(context, ref),
                          icon: const Icon(Icons.cloud_sync_outlined, size: 17),
                          label: Text(
                            tr('立即同步'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: session.busy
                              ? null
                              : () => authorizeWorkspaceData(context, ref),
                          icon: const Icon(
                            Icons.verified_user_outlined,
                            size: 17,
                          ),
                          label: Text(
                            workspace.isAdmin ? tr('授权军团数据') : tr('授权数据源'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (workspace.isAdmin &&
                      authorizationsKnown &&
                      hasAuthorization == false) ...[
                    const SizedBox(height: 8),
                    _AuthorizeRow(
                      busy: session.busy,
                      onAuthorize: () => authorizeWorkspaceData(context, ref),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Reveal(
              index: 3,
              child: _MetricsStrip(
                membersKnown: membersAsync.hasValue,
                memberCount: members.length,
                activeCount: activeMembers,
                canViewMembers: canViewMembers,
                onMembers: canViewMembers && onNavigate != null
                    ? () => onNavigate!(1)
                    : null,
                structuresKnown: structuresAsync.hasValue,
                structureCount: structures.length,
                urgentStructures: urgentStructures,
                soonStructures: soonStructures,
                canViewStructures: workspace.canView('structures'),
                onStructures: workspace.canView('structures')
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const StructuresScreen(),
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            Reveal(
              index: 4,
              child: _StatusStrip(
                syncErrors: syncErrors,
                syncCount: syncItems.length,
                latestSync: latestSync,
                alerts: alerts,
                criticalAlerts: criticalAlerts,
                onOpenSync: () => _showSyncSheet(context, ref),
                onOpenAlerts: alerts.isEmpty
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AlertsScreen(),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Reveal(
              index: 5,
              child: _ShortcutRow(
                workspace: workspace,
                onOpenAdmin: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WorkspaceAdminScreen(),
                  ),
                ),
                onOpenDirectory: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CorpDirectoryScreen(),
                  ),
                ),
                onOpenStructures: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StructuresScreen(),
                  ),
                ),
                onOpenAlerts: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AlertsScreen()),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Reveal(index: 6, child: _VisibilityRow(workspace: workspace)),
          ],
        ),
      ),
    );
  }

  Future<void> _showSyncSheet(BuildContext context, WidgetRef ref) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (sheetContext) => const _SyncSheet(),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.groups,
    required this.walletTotal,
    required this.hasWallet,
    this.onTap,
  });

  final HostAssetGroups? groups;
  final double walletTotal;
  final bool hasWallet;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final assetValue = groups?.estimatedValue;
    return PressableScale(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1C1C1E), Color(0xFF0A0A0B)],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x24000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -42,
              top: -58,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.055),
                ),
              ),
            ),
            Positioned(
              right: 46,
              bottom: -80,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent.withValues(alpha: 0.16),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 14, 17, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 25,
                        height: 25,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.trending_up_rounded,
                          color: Colors.white,
                          size: 15,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          tr('预估资产价值'),
                          style: const TextStyle(
                            color: Color(0xFFD1D1D6),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tr('Jita 卖单最低价'),
                          style: const TextStyle(
                            color: Color(0xFFE5E5EA),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  if (assetValue != null)
                    AnimatedNumber(
                      value: assetValue,
                      format: (value) => formatIsk(value.toString()),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 31,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                        height: 1.1,
                      ),
                    )
                  else
                    const Text(
                      '—',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 31,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                  const SizedBox(height: 9),
                  Container(
                    height: 0.8,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _HeroMetric(
                          label: tr('军团钱包余额合计'),
                          value: hasWallet
                              ? formatIsk(walletTotal.toString())
                              : '—',
                        ),
                      ),
                      Container(
                        width: 0.8,
                        height: 26,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _HeroMetric(
                          label: tr('资产条目'),
                          value: groups == null ? '—' : '${groups!.totalItems}',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xFFA1A1A6), fontSize: 10.5),
        ),
        const SizedBox(height: 1),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _AuthorizeRow extends StatelessWidget {
  const _AuthorizeRow({required this.busy, required this.onAuthorize});

  final bool busy;
  final VoidCallback onAuthorize;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      glowColor: AppColors.amber,
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      radius: 15,
      child: Row(
        children: [
          const IconTile(
            icon: Icons.verified_user_outlined,
            color: AppColors.amber,
            size: 28,
            radius: 8,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr('尚未授权军团数据'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: busy ? null : onAuthorize,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(tr('授权 EVE 数据')),
          ),
        ],
      ),
    );
  }
}

class _MetricsStrip extends StatelessWidget {
  const _MetricsStrip({
    required this.membersKnown,
    required this.memberCount,
    required this.activeCount,
    required this.canViewMembers,
    this.onMembers,
    required this.structuresKnown,
    required this.structureCount,
    required this.urgentStructures,
    required this.soonStructures,
    required this.canViewStructures,
    this.onStructures,
  });

  final bool membersKnown;
  final int memberCount;
  final int activeCount;
  final bool canViewMembers;
  final VoidCallback? onMembers;
  final bool structuresKnown;
  final int structureCount;
  final int urgentStructures;
  final int soonStructures;
  final bool canViewStructures;
  final VoidCallback? onStructures;

  @override
  Widget build(BuildContext context) {
    final structureColor = urgentStructures > 0
        ? AppColors.danger
        : soonStructures > 0
        ? AppColors.amber
        : AppColors.success;
    final structureHint = !structuresKnown
        ? tr('尚未同步')
        : structureCount == 0
        ? tr('尚未同步')
        : urgentStructures > 0
        ? trf('{0} 条紧急', [urgentStructures])
        : soonStructures > 0
        ? trf('{0} 条提醒', [soonStructures])
        : tr('燃料充足');
    final memberHint = !membersKnown || memberCount == 0
        ? tr('尚未同步')
        : trf('{0} 位活跃', [activeCount]);
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      radius: 18,
      child: Row(
        children: [
          Expanded(
            child: PressableScale(
              onTap: onMembers,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                child: Row(
                  children: [
                    const IconTile(
                      icon: Icons.groups_rounded,
                      color: AppColors.accent,
                      size: 30,
                      radius: 9,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                membersKnown && canViewMembers
                                    ? '$memberCount'
                                    : '—',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  letterSpacing: -0.3,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  tr('军团成员'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            memberHint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textFaint,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 0.8, height: 28, color: AppColors.hairline),
          Expanded(
            child: PressableScale(
              onTap: onStructures,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                child: Row(
                  children: [
                    IconTile(
                      icon: Icons.apartment_rounded,
                      color: canViewStructures
                          ? structureColor
                          : AppColors.textFaint,
                      size: 30,
                      radius: 9,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                structuresKnown && canViewStructures
                                    ? '$structureCount'
                                    : '—',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  letterSpacing: -0.3,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  tr('建筑总数'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            structureHint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: urgentStructures > 0 || soonStructures > 0
                                  ? structureColor
                                  : AppColors.textFaint,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.syncErrors,
    required this.syncCount,
    required this.latestSync,
    required this.alerts,
    required this.criticalAlerts,
    required this.onOpenSync,
    this.onOpenAlerts,
  });

  final int syncErrors;
  final int syncCount;
  final DateTime? latestSync;
  final List<HostAlert> alerts;
  final int criticalAlerts;
  final VoidCallback onOpenSync;
  final VoidCallback? onOpenAlerts;

  @override
  Widget build(BuildContext context) {
    final syncColor = syncErrors > 0
        ? AppColors.danger
        : syncCount == 0
        ? AppColors.textFaint
        : AppColors.success;
    final syncLabel = syncCount == 0
        ? tr('尚未同步')
        : syncErrors > 0
        ? trf('{0} 项失败', [syncErrors])
        : tr('全部正常');
    final alertColor = alerts.isEmpty
        ? AppColors.success
        : criticalAlerts > 0
        ? AppColors.danger
        : AppColors.amber;
    final alertLabel = alerts.isEmpty
        ? tr('当前没有告警')
        : criticalAlerts > 0
        ? trf('{0} 条紧急告警', [criticalAlerts])
        : trf('{0} 条提醒', [alerts.length]);
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      radius: 18,
      child: Row(
        children: [
          Expanded(
            child: PressableScale(
              onTap: onOpenSync,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                child: Row(
                  children: [
                    _StatusDot(
                      color: syncColor,
                      pulse: syncErrors == 0 && syncCount > 0,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('同步状态'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            syncCount == 0
                                ? syncLabel
                                : '$syncLabel · ${formatRelative(latestSync)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: syncErrors > 0
                                  ? AppColors.danger
                                  : AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 0.8, height: 26, color: AppColors.hairline),
          Expanded(
            child: PressableScale(
              onTap: onOpenAlerts,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                child: Row(
                  children: [
                    _StatusDot(color: alertColor, pulse: criticalAlerts == 0),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('系统告警'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            alertLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: criticalAlerts > 0
                                  ? AppColors.danger
                                  : AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, this.pulse = false});

  final Color color;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (!pulse) return dot;
    return dot
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .fadeIn(duration: 1200.ms, begin: 0.45);
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.workspace,
    required this.onOpenAdmin,
    required this.onOpenDirectory,
    required this.onOpenStructures,
    required this.onOpenAlerts,
  });

  final WorkspaceAccess workspace;
  final VoidCallback onOpenAdmin;
  final VoidCallback onOpenDirectory;
  final VoidCallback onOpenStructures;
  final VoidCallback onOpenAlerts;

  @override
  Widget build(BuildContext context) {
    final canDirectory =
        workspace.canView('titles') || workspace.canView('divisions');
    final tiles = <Widget>[
      if (workspace.isAdmin)
        _ShortcutTile(
          icon: Icons.group_add_outlined,
          color: AppColors.secondary,
          label: tr('邀请与权限'),
          onTap: onOpenAdmin,
        ),
      if (canDirectory)
        _ShortcutTile(
          icon: Icons.workspace_premium_outlined,
          color: AppColors.amber,
          label: tr('头衔与分栏'),
          onTap: onOpenDirectory,
        ),
      if (workspace.canView('structures'))
        _ShortcutTile(
          icon: Icons.apartment_outlined,
          color: AppColors.success,
          label: tr('建筑与燃料'),
          onTap: onOpenStructures,
        ),
      _ShortcutTile(
        icon: Icons.notifications_none_rounded,
        color: AppColors.accent,
        label: tr('系统告警'),
        onTap: onOpenAlerts,
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
        radius: 16,
        child: Column(
          children: [
            IconTile(icon: icon, color: color, size: 28, radius: 9),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilityRow extends StatelessWidget {
  const _VisibilityRow({required this.workspace});

  final WorkspaceAccess workspace;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.visibility_outlined,
                size: 15,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                tr('我的可见范围'),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: workspace.effectiveModules.isEmpty
                    ? Text(
                        tr('暂无可见模块'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.amber,
                          fontSize: 11,
                        ),
                      )
                    : Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final module in dataModuleOrder)
                            if (workspace.effectiveModules.contains(module))
                              Pill(label: moduleLabel(module)),
                        ],
                      ),
              ),
            ],
          ),
          if (workspace.overrides.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              trf('例外授权：{0}', [
                workspace.overrides.entries
                    .map(
                      (e) =>
                          '${moduleLabel(e.key)} ${e.value == 'allow' ? tr('允许') : tr('拒绝')}',
                    )
                    .join('，'),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _SyncSheet extends ConsumerWidget {
  const _SyncSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(syncStatusProvider);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    tr('同步状态'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: tr('刷新'),
                    onPressed: () => ref.invalidate(syncStatusProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                tr('还没有同步记录。授权数据并点击“立即同步”后，这里会显示每个资源的结果。'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: statusAsync.when(
                  data: (list) {
                    if (list.isEmpty) {
                      return GlassPanel(
                        child: EmptyState(
                          icon: Icons.sync_rounded,
                          title: tr('还没有同步记录'),
                        ),
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: list.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 18),
                      itemBuilder: (context, index) =>
                          _SyncSheetRow(item: list[index]),
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, stack) => GlassPanel(
                    child: EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: tr('同步状态读取失败。'),
                      action: TextButton(
                        onPressed: () => ref.invalidate(syncStatusProvider),
                        child: Text(tr('重试')),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncSheetRow extends StatelessWidget {
  const _SyncSheetRow({required this.item});

  final SyncResourceStatus item;

  @override
  Widget build(BuildContext context) {
    final isError = item.status == 'error';
    final color = isError
        ? AppColors.danger
        : item.status == 'synced'
        ? AppColors.success
        : AppColors.textMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  resourceLabel(item.resource),
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                syncStatusLabel(item.status),
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              trf('最近成功 {0}', [formatRelative(item.lastSuccessAt)]),
              style: const TextStyle(
                color: AppColors.textFaint,
                fontSize: 11.5,
              ),
            ),
          ),
          if (isError && item.lastErrorMessage != null) ...[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(
                item.lastErrorMessage!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
