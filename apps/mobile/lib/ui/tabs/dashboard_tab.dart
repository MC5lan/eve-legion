import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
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
import '../widgets/ios_widgets.dart';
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
    final syncItems = syncAsync.asData?.value ?? const <SyncResourceStatus>[];

    final hasAuthorization = authorizationsAsync?.asData?.value.isNotEmpty;
    final authorizationsKnown =
        authorizationsAsync == null || authorizationsAsync.hasValue;

    var walletTotal = 0.0;
    for (final wallet in wallets) {
      walletTotal += double.tryParse(wallet.balance) ?? 0;
    }
    final assetPage = assetAsync.asData?.value;
    final canViewAssets = workspace.canView('assets');
    final canViewWallets = workspace.canView('wallets');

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

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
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
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 15,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (workspace.isCeo)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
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
        const SizedBox(height: 14),
        Reveal(
          index: 1,
          child: _HeroCard(
            assetPage: assetPage,
            canViewAssets: canViewAssets,
            walletTotal: walletTotal,
            canViewWallets: canViewWallets,
            onTap: canViewAssets && onNavigate != null
                ? () => onNavigate!(2)
                : null,
          ),
        ),
        const SizedBox(height: 12),
        Reveal(
          index: 2,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: session.busy
                          ? null
                          : () => syncWorkspaceNow(context, ref),
                      icon: const Icon(Icons.cloud_sync_outlined, size: 18),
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
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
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
              if (workspace.isAdmin &&
                  authorizationsKnown &&
                  hasAuthorization == false) ...[
                const SizedBox(height: 10),
                _AuthorizeCard(
                  busy: session.busy,
                  onAuthorize: () => authorizeWorkspaceData(context, ref),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Reveal(
          index: 3,
          child: Row(
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.groups_rounded,
                  color: AppColors.accent,
                  label: tr('军团成员'),
                  valueLabel: members.isEmpty ? '—' : '${members.length}',
                  numeric: members.isEmpty ? null : members.length.toDouble(),
                  hint: members.isEmpty
                      ? tr('尚未同步')
                      : trf('{0} 位活跃', [activeMembers]),
                  onTap: workspace.canView('members') && onNavigate != null
                      ? () => onNavigate!(1)
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.apartment_rounded,
                  color: urgentStructures > 0
                      ? AppColors.danger
                      : soonStructures > 0
                      ? AppColors.amber
                      : AppColors.success,
                  label: tr('建筑总数'),
                  valueLabel: structures.isEmpty ? '—' : '${structures.length}',
                  numeric: structures.isEmpty
                      ? null
                      : structures.length.toDouble(),
                  hint: structures.isEmpty
                      ? tr('尚未同步')
                      : urgentStructures > 0
                      ? trf('{0} 条紧急', [urgentStructures])
                      : soonStructures > 0
                      ? trf('{0} 条提醒', [soonStructures])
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
        const SizedBox(height: 12),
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
              MaterialPageRoute<void>(builder: (_) => const StructuresScreen()),
            ),
            onOpenAlerts: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AlertsScreen()),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Reveal(index: 6, child: _VisibilityCard(workspace: workspace)),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            tr('数据权限由你的 EVE 角色决定，工作区管理员可以设置例外授权。'),
            style: const TextStyle(
              color: AppColors.textFaint,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showSyncSheet(BuildContext context, WidgetRef ref) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (sheetContext) => _SyncSheet(),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.assetPage,
    required this.canViewAssets,
    required this.walletTotal,
    required this.canViewWallets,
    this.onTap,
  });

  final HostAssetPage? assetPage;
  final bool canViewAssets;
  final double walletTotal;
  final bool canViewWallets;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final assetValue = assetPage?.estimatedValue;
    final hasAssetValue = canViewAssets && assetValue != null;
    final hasWallet = canViewWallets && walletTotal != 0;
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
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 28,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -46,
              top: -64,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.055),
                ),
              ),
            ),
            Positioned(
              right: 42,
              bottom: -86,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent.withValues(alpha: 0.16),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.trending_up_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('预估资产价值'),
                          style: const TextStyle(
                            color: Color(0xFFD1D1D6),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tr('Jita 卖单最低价'),
                          style: const TextStyle(
                            color: Color(0xFFE5E5EA),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (hasAssetValue)
                    AnimatedNumber(
                      value: assetValue,
                      format: (value) => formatIsk(value.toString()),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.9,
                        height: 1.12,
                      ),
                    )
                  else
                    const Text(
                      '—',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        height: 1.12,
                      ),
                    ),
                  const SizedBox(height: 14),
                  Container(
                    height: 0.8,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('军团钱包余额合计'),
                              style: const TextStyle(
                                color: Color(0xFFA1A1A6),
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (hasWallet)
                              AnimatedNumber(
                                value: walletTotal,
                                format: (value) => formatIsk(value.toString()),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.2,
                                ),
                              )
                            else
                              const Text(
                                '—',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        width: 0.8,
                        height: 30,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('资产条目'),
                              style: const TextStyle(
                                color: Color(0xFFA1A1A6),
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (assetPage != null)
                              AnimatedNumber(
                                value: assetPage!.totalItems.toDouble(),
                                format: (value) => '${value.round()}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.2,
                                ),
                              )
                            else
                              const Text(
                                '—',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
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
          ],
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
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          const IconTile(
            icon: Icons.verified_user_outlined,
            color: AppColors.amber,
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('尚未授权军团数据'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tr('管理员需要授权一个拥有军团数据权限的 EVE 角色，主机才能开始同步。'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: busy ? null : onAuthorize,
            child: Text(tr('授权 EVE 数据')),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.valueLabel,
    this.numeric,
    required this.hint,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String valueLabel;
  final double? numeric;
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 13),
        radius: 22,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(icon: icon, color: color, size: 32),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (onTap != null)
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textFaint,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (numeric != null)
              AnimatedNumber(
                value: numeric!,
                format: (value) => '${value.round()}',
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  height: 1.1,
                ),
              )
            else
              Text(
                valueLabel,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  height: 1.1,
                ),
              ),
            const SizedBox(height: 3),
            Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color == AppColors.success ? AppColors.textMuted : color,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      radius: 20,
      child: Row(
        children: [
          Expanded(
            child: PressableScale(
              onTap: onOpenSync,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    _StatusDot(
                      color: syncColor,
                      pulse: syncErrors == 0 && syncCount > 0,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('同步状态'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 1),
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
                              fontSize: 11.5,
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
          Container(width: 0.8, height: 30, color: AppColors.hairline),
          Expanded(
            child: PressableScale(
              onTap: onOpenAlerts,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    _StatusDot(color: alertColor, pulse: criticalAlerts == 0),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('系统告警'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            alertLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: criticalAlerts > 0
                                  ? AppColors.danger
                                  : AppColors.textMuted,
                              fontSize: 11.5,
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
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (!pulse) return dot;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.55, end: 1),
      duration: const Duration(milliseconds: 1300),
      curve: Curves.easeInOut,
      builder: (context, value, child) => Opacity(opacity: value, child: child),
      onEnd: () {},
      child: dot,
    );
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        radius: 18,
        child: Column(
          children: [
            IconTile(icon: icon, color: color, size: 34, radius: 11),
            const SizedBox(height: 7),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilityCard extends StatelessWidget {
  const _VisibilityCard({required this.workspace});

  final WorkspaceAccess workspace;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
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
              const SizedBox(width: 7),
              Text(
                tr('我的可见范围'),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          if (workspace.effectiveModules.isEmpty)
            Text(
              tr('当前没有可查看的军团数据。请检查角色是否仍在军团内，以及游戏内职位。'),
              style: const TextStyle(
                color: AppColors.amber,
                fontSize: 13,
                height: 1.45,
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
            const SizedBox(height: 9),
            Text(
              trf('例外授权：{0}', [
                workspace.overrides.entries
                    .map(
                      (e) =>
                          '${moduleLabel(e.key)} ${e.value == 'allow' ? tr('允许') : tr('拒绝')}',
                    )
                    .join('，'),
              ]),
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _SyncSheet extends ConsumerWidget {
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
              const SizedBox(height: 4),
              Text(
                tr('还没有同步记录。授权数据并点击“立即同步”后，这里会显示每个资源的结果。'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: statusAsync.when(
                  data: (list) {
                    if (list.isEmpty) {
                      return const EmptyState(
                        icon: Icons.sync_rounded,
                        title: '—',
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: list.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 22),
                      itemBuilder: (context, index) =>
                          _SyncSheetRow(item: list[index]),
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, stack) => EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: tr('同步状态读取失败。'),
                    action: TextButton(
                      onPressed: () => ref.invalidate(syncStatusProvider),
                      child: Text(tr('重试')),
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
      padding: const EdgeInsets.symmetric(vertical: 11),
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
                    fontSize: 14.5,
                  ),
                ),
              ),
              Text(
                syncStatusLabel(item.status),
                style: TextStyle(
                  color: color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              trf('最近成功 {0}', [formatRelative(item.lastSuccessAt)]),
              style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ),
          if (isError && item.lastErrorMessage != null) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(
                item.lastErrorMessage!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 12,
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
