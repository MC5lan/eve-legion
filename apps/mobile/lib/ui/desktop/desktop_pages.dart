import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/structure_status.dart';
import '../../l10n/l10n.dart';
import '../../l10n/language_controller.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/alerts_screen.dart';
import '../screens/asset_explorer_screens.dart';
import '../screens/corp_directory_screen.dart';
import '../screens/data_sources_screen.dart';
import '../screens/host_manager_screen_web.dart'
    if (dart.library.io) '../screens/host_manager_screen.dart';
import '../screens/structures_screen.dart';
import '../screens/wallet_ledger_screen.dart';
import '../screens/wallet_transactions_screen.dart';
import '../screens/workspace_admin_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

void _pushScreen(BuildContext context, Widget screen) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

// ---------------------------------------------------------------------------
// Shared desktop building blocks
// ---------------------------------------------------------------------------

class DesktopPage extends StatelessWidget {
  const DesktopPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 40),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: child,
        ),
      ),
    );
  }
}

class DesktopHeader extends StatelessWidget {
  const DesktopHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.8,
                  height: 1.15,
                  color: AppColors.text,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actions != null && actions!.isNotEmpty) ...[
          const SizedBox(width: 20),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions!,
            ),
          ),
        ],
      ],
    );
  }
}

class _DesktopTwoColumn extends StatelessWidget {
  const _DesktopTwoColumn({
    required this.left,
    required this.right,
    this.leftFlex = 5,
    this.rightFlex = 7,
  });

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 660) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: 22), right],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: leftFlex, child: left),
            const SizedBox(width: 22),
            Expanded(flex: rightFlex, child: right),
          ],
        );
      },
    );
  }
}

class _PanelHeading extends StatelessWidget {
  const _PanelHeading({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

class _DesktopLinkTile extends StatelessWidget {
  const _DesktopLinkTile({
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
      borderRadius: BorderRadius.circular(14),
      hoverColor: AppColors.surfaceLow,
      splashColor: Colors.transparent,
      highlightColor: const Color(0x0A000000),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 34, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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

class _DesktopStatCard extends StatelessWidget {
  const _DesktopStatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.hint,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = GlassPanel(
      padding: const EdgeInsets.all(16),
      radius: 18,
      child: Row(
        children: [
          IconTile(icon: icon, color: color, size: 38, radius: 11),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    height: 1.2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return onTap == null
        ? card
        : PressableScale(onTap: onTap, scale: 0.985, child: card);
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

// ---------------------------------------------------------------------------
// Command deck (dashboard)
// ---------------------------------------------------------------------------

class DesktopDashboardTab extends ConsumerWidget {
  const DesktopDashboardTab({super.key, this.onNavigate});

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
    final syncErrors = syncItems
        .where((item) => item.status == 'error')
        .toList();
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
    final canViewStructures = workspace.canView('structures');

    final structureColor = urgentStructures > 0
        ? AppColors.danger
        : soonStructures > 0
        ? AppColors.amber
        : AppColors.success;
    final structureHint =
        !structuresAsync.hasValue || structures.isEmpty || !canViewStructures
        ? tr('尚未同步')
        : urgentStructures > 0
        ? trf('{0} 条紧急', [urgentStructures])
        : soonStructures > 0
        ? trf('{0} 条提醒', [soonStructures])
        : tr('燃料充足');
    final memberHint =
        !membersAsync.hasValue || members.isEmpty || !canViewMembers
        ? tr('尚未同步')
        : trf('{0} 位活跃', [activeMembers]);
    final alertHint = alerts.isEmpty
        ? tr('当前没有告警')
        : criticalAlerts > 0
        ? trf('{0} 条紧急告警', [criticalAlerts])
        : trf('{0} 条提醒', [alerts.length]);
    final syncLabel = syncItems.isEmpty
        ? tr('尚未同步')
        : syncErrors.isNotEmpty
        ? trf('{0} 项失败', [syncErrors.length])
        : tr('全部正常');
    final syncColor = syncErrors.isNotEmpty
        ? AppColors.danger
        : syncItems.isEmpty
        ? AppColors.textFaint
        : AppColors.success;

    final canDirectory =
        workspace.canView('titles') || workspace.canView('divisions');
    final shortcuts = <Widget>[
      if (workspace.isAdmin)
        _DesktopLinkTile(
          icon: Icons.manage_accounts_outlined,
          color: AppColors.secondary,
          title: tr('工作区管理'),
          subtitle: tr('邀请管理员、成员与例外授权'),
          onTap: () => _pushScreen(context, const WorkspaceAdminScreen()),
        ),
      if (canDirectory)
        _DesktopLinkTile(
          icon: Icons.workspace_premium_outlined,
          color: AppColors.amber,
          title: tr('军团资料'),
          subtitle: tr('头衔定义、机库与钱包分栏'),
          onTap: () => _pushScreen(context, const CorpDirectoryScreen()),
        ),
      if (canViewStructures)
        _DesktopLinkTile(
          icon: Icons.apartment_outlined,
          color: AppColors.success,
          title: tr('建筑与燃料'),
          subtitle: tr('建筑状态与燃料到期预警'),
          onTap: () => _pushScreen(context, const StructuresScreen()),
        ),
      _DesktopLinkTile(
        icon: Icons.notifications_none_rounded,
        color: AppColors.accent,
        title: tr('系统告警'),
        subtitle: tr('查看系统告警'),
        onTap: () => _pushScreen(context, const AlertsScreen()),
      ),
    ];

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DashboardHero(
          groups: groups,
          walletTotal: walletTotal,
          hasWallet: canViewWallets && wallets.isNotEmpty,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: session.busy
                    ? null
                    : () => syncWorkspaceNow(context, ref),
                icon: const Icon(Icons.cloud_sync_outlined, size: 18),
                label: Text(tr('立即同步')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: session.busy
                    ? null
                    : () => authorizeWorkspaceData(context, ref),
                icon: const Icon(Icons.verified_user_outlined, size: 18),
                label: Text(workspace.isAdmin ? tr('授权军团数据') : tr('授权数据源')),
              ),
            ),
          ],
        ),
        if (workspace.isAdmin &&
            authorizationsKnown &&
            hasAuthorization == false) ...[
          const SizedBox(height: 12),
          GlassPanel(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            radius: 16,
            glowColor: AppColors.amber,
            child: Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 18,
                  color: AppColors.amber,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('尚未授权军团数据'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: session.busy
                      ? null
                      : () => authorizeWorkspaceData(context, ref),
                  child: Text(tr('授权 EVE 数据')),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 560 ? 3 : 2;
            final cardWidth =
                (constraints.maxWidth - 12 * (columns - 1)) / columns;
            final cards = <Widget>[
              _DesktopStatCard(
                icon: Icons.groups_rounded,
                color: AppColors.accent,
                label: tr('军团成员'),
                value: membersAsync.hasValue && canViewMembers
                    ? '${members.length}'
                    : '—',
                hint: memberHint,
                onTap: canViewMembers && onNavigate != null
                    ? () => onNavigate!(1)
                    : null,
              ),
              _DesktopStatCard(
                icon: Icons.apartment_rounded,
                color: canViewStructures ? structureColor : AppColors.textFaint,
                label: tr('建筑总数'),
                value: structuresAsync.hasValue && canViewStructures
                    ? '${structures.length}'
                    : '—',
                hint: structureHint,
                onTap: canViewStructures
                    ? () => _pushScreen(context, const StructuresScreen())
                    : null,
              ),
              _DesktopStatCard(
                icon: Icons.notifications_none_rounded,
                color: alerts.isEmpty
                    ? AppColors.success
                    : criticalAlerts > 0
                    ? AppColors.danger
                    : AppColors.amber,
                label: tr('系统告警'),
                value: alertsAsync.hasValue ? '${alerts.length}' : '—',
                hint: alertHint,
                onTap: alerts.isEmpty
                    ? null
                    : () => _pushScreen(context, const AlertsScreen()),
              ),
            ];
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final card in cards)
                  SizedBox(width: cardWidth, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        GlassPanel(
          padding: const EdgeInsets.all(16),
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(
                    icon: Icons.cloud_sync_rounded,
                    color: syncColor,
                    size: 34,
                    radius: 10,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _StatusDot(color: syncColor),
                            const SizedBox(width: 7),
                            Text(
                              tr('同步状态'),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          latestSync == null
                              ? tr('尚未同步')
                              : trf('最近同步 {0}', [formatRelative(latestSync)]),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    syncLabel,
                    style: TextStyle(
                      color: syncErrors.isNotEmpty
                          ? AppColors.danger
                          : AppColors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (syncErrors.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final item in syncErrors.take(5))
                      Pill(
                        label: resourceLabel(item.resource),
                        color: AppColors.danger,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          radius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _PanelHeading(title: tr('快捷入口')),
              ),
              const SizedBox(height: 4),
              for (var i = 0; i < shortcuts.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                shortcuts[i],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _VisibilityPanel(workspace: workspace),
      ],
    );

    return DesktopPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopHeader(
            title: tr('指挥舱'),
            subtitle: trf('欢迎回来，{0}', [characterName]),
            actions: [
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
          const SizedBox(height: 22),
          _DesktopTwoColumn(
            leftFlex: 7,
            rightFlex: 4,
            left: left,
            right: right,
          ),
        ],
      ),
    );
  }
}

class _DashboardHero extends StatelessWidget {
  const _DashboardHero({
    required this.groups,
    required this.walletTotal,
    required this.hasWallet,
  });

  final HostAssetGroups? groups;
  final double walletTotal;
  final bool hasWallet;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C1C1E), Color(0xFF09090A)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 26,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -64,
            top: -72,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.055),
              ),
            ),
          ),
          Positioned(
            right: 96,
            bottom: -118,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent.withValues(alpha: 0.16),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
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
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        tr('预估资产价值'),
                        style: const TextStyle(
                          color: Color(0xFFD1D1D6),
                          fontSize: 13,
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
                const SizedBox(height: 12),
                FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: groups != null
                      ? AnimatedNumber(
                          value: groups!.estimatedValue,
                          format: (value) => formatIsk(value.toString()),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 42,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.2,
                            height: 1.06,
                          ),
                        )
                      : const Text(
                          '—',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 42,
                            fontWeight: FontWeight.w700,
                            height: 1.06,
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 0.8,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                      height: 34,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                    Expanded(
                      child: _HeroMetric(
                        label: tr('资产条目'),
                        value: groups == null ? '—' : '${groups!.totalItems}',
                      ),
                    ),
                    Container(
                      width: 0.8,
                      height: 34,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                    Expanded(
                      child: _HeroMetric(
                        label: tr('位置'),
                        value: groups == null
                            ? '—'
                            : '${groups!.distinctLocations}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
          style: const TextStyle(color: Color(0xFFA1A1A6), fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _VisibilityPanel extends StatelessWidget {
  const _VisibilityPanel({required this.workspace});

  final WorkspaceAccess workspace;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(
                icon: Icons.visibility_outlined,
                color: AppColors.accent,
                size: 34,
                radius: 10,
              ),
              const SizedBox(width: 11),
              Expanded(child: _PanelHeading(title: tr('我的可见范围'))),
            ],
          ),
          const SizedBox(height: 12),
          if (workspace.effectiveModules.isEmpty)
            Text(
              tr('暂无可见模块'),
              style: const TextStyle(color: AppColors.amber, fontSize: 12),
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
            const SizedBox(height: 12),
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
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Members
// ---------------------------------------------------------------------------

class DesktopMembersTab extends ConsumerWidget {
  const DesktopMembersTab({
    super.key,
    required this.onOpenMembers,
    required this.onOpenEvents,
  });

  final VoidCallback onOpenMembers;
  final VoidCallback onOpenEvents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();

    final membersAsync = ref.watch(membersProvider);
    final members = membersAsync.asData?.value ?? const <HostMember>[];
    final events =
        ref.watch(memberEventsProvider).asData?.value ??
        const <HostMemberEvent>[];
    final memberRoles =
        ref.watch(memberRolesProvider).asData?.value ??
        const <HostMemberRole>[];

    final activeCount = members.where((member) => member.isActive).length;
    final leftCount = members.length - activeCount;

    final roleCounts = <String, int>{};
    final rolesByCharacter = <String, Set<String>>{};
    for (final row in memberRoles) {
      rolesByCharacter[row.characterId] = row.roles;
      for (final role in row.roles) {
        roleCounts[role] = (roleCounts[role] ?? 0) + 1;
      }
    }
    final topRoles = roleCounts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });

    final preview = [...members]
      ..sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return (a.name ?? a.characterId).compareTo(b.name ?? b.characterId);
      });

    return DesktopPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopHeader(
            title: tr('军团成员'),
            subtitle: tr('成员加入与离开由主机定时对比完整名单生成。'),
            actions: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                onPressed: onOpenMembers,
                icon: const Icon(Icons.groups_rounded, size: 18),
                label: Text(tr('成员名单')),
              ),
            ],
          ),
          const SizedBox(height: 22),
          membersAsync.when(
            loading: () => const GlassPanel(
              padding: EdgeInsets.all(18),
              radius: 20,
              child: ListSkeleton(rows: 6, rowHeight: 52),
            ),
            error: (error, stack) => GlassPanel(
              padding: const EdgeInsets.all(8),
              radius: 20,
              child: EmptyState(
                icon: Icons.error_outline_rounded,
                title: tr('成员数据读取失败'),
                message: error is HostApiException
                    ? error.message
                    : tr('主机暂时没有响应。'),
                action: TextButton(
                  onPressed: () => ref.invalidate(membersProvider),
                  child: Text(tr('重试')),
                ),
              ),
            ),
            data: (loaded) {
              if (loaded.isEmpty) {
                return GlassPanel(
                  padding: const EdgeInsets.all(8),
                  radius: 20,
                  child: EmptyState(
                    icon: Icons.groups_outlined,
                    title: tr('还没有同步成员'),
                    message: tr('返回指挥舱授权军团数据并执行一次同步，成员名单会出现在这里。'),
                  ),
                );
              }
              final maxRoleCount = topRoles.isEmpty ? 1 : topRoles.first.value;
              return _DesktopTwoColumn(
                leftFlex: 5,
                rightFlex: 7,
                left: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GlassPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      radius: 20,
                      child: Row(
                        children: [
                          Expanded(
                            child: _MemberStat(
                              label: tr('全部'),
                              value: members.length,
                              color: AppColors.ink,
                            ),
                          ),
                          Container(
                            width: 0.8,
                            height: 30,
                            color: AppColors.hairline,
                          ),
                          Expanded(
                            child: _MemberStat(
                              label: tr('活跃'),
                              value: activeCount,
                              color: AppColors.success,
                            ),
                          ),
                          Container(
                            width: 0.8,
                            height: 30,
                            color: AppColors.hairline,
                          ),
                          Expanded(
                            child: _MemberStat(
                              label: tr('离开'),
                              value: leftCount,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    GlassPanel(
                      padding: const EdgeInsets.all(18),
                      radius: 20,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PanelHeading(
                            title: tr('角色分布'),
                            trailing: Text(
                              trf('{0} 位活跃', [activeCount]),
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (topRoles.isEmpty)
                            Text(
                              tr('暂无同步的角色数据'),
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 12,
                              ),
                            )
                          else
                            for (final entry in topRoles.take(5))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 11),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 112,
                                      child: Text(
                                        entry.key,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: (entry.value / maxRoleCount)
                                              .clamp(0.0, 1.0),
                                          minHeight: 8,
                                          backgroundColor:
                                              AppColors.surfaceHigh,
                                          color: entry.key == 'Director'
                                              ? AppColors.amber
                                              : AppColors.secondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      width: 26,
                                      child: Text(
                                        '${entry.value}',
                                        textAlign: TextAlign.end,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
                right: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(18, 14, 12, 8),
                      radius: 20,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PanelHeading(
                            title: tr('成员预览'),
                            trailing: TextButton(
                              onPressed: onOpenMembers,
                              child: Text(tr('成员名单')),
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (var i = 0; i < preview.take(7).length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _MemberPreviewRow(
                              member: preview[i],
                              roles:
                                  rolesByCharacter[preview[i].characterId] ??
                                  const {},
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
                      radius: 20,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PanelHeading(
                            title: tr('最近变动'),
                            trailing: events.length > 5
                                ? TextButton(
                                    onPressed: onOpenEvents,
                                    child: Text(tr('全部')),
                                  )
                                : null,
                          ),
                          const SizedBox(height: 4),
                          if (events.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                tr('最近没有成员加入或离开。'),
                                style: const TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          else
                            for (final event in events.take(5))
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 7,
                                ),
                                child: _EventRow(event: event),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MemberStat extends StatelessWidget {
  const _MemberStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedNumber(
          value: value.toDouble(),
          format: (animated) => '${animated.round()}',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.1,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _MemberPreviewRow extends StatelessWidget {
  const _MemberPreviewRow({required this.member, required this.roles});

  final HostMember member;
  final Set<String> roles;

  @override
  Widget build(BuildContext context) {
    final name = member.name ?? trf('角色 {0}', [member.characterId]);
    final roleText = roles.isEmpty
        ? tr('军团成员')
        : (roles.toList()..sort()).take(2).join(' · ');
    final presenceColor = member.isActive
        ? AppColors.success
        : AppColors.textFaint;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line, width: 0.8),
            ),
            child: EvePortrait(
              characterId: member.characterId,
              size: 36,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                    color: member.isActive
                        ? AppColors.text
                        : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  roleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _StatusDot(color: presenceColor),
          const SizedBox(width: 5),
          Text(
            member.isActive ? tr('活跃') : tr('离开'),
            style: TextStyle(
              color: presenceColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final HostMemberEvent event;

  @override
  Widget build(BuildContext context) {
    final joined = event.eventType == 'joined';
    return Row(
      children: [
        Icon(
          joined
              ? Icons.person_add_alt_1_outlined
              : Icons.person_remove_alt_1_outlined,
          size: 16,
          color: joined ? AppColors.success : AppColors.textMuted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${event.name ?? trf('角色 {0}', [event.characterId])} ${eventLabel(event.eventType)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatRelative(event.detectedAt),
          style: const TextStyle(color: AppColors.textFaint, fontSize: 11.5),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Assets
// ---------------------------------------------------------------------------

class DesktopAssetsTab extends ConsumerWidget {
  const DesktopAssetsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();

    ref.listen<AsyncValue<List<SyncResourceStatus>>>(syncStatusProvider, (
      previous,
      next,
    ) {
      if (previous != null && next.hasValue && !next.isLoading) {
        ref.invalidate(assetGroupsProvider);
        ref.invalidate(assetSummaryProvider);
        ref.invalidate(assetEventsProvider);
      }
    });

    final groupsAsync = ref.watch(assetGroupsProvider);

    return DesktopPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopHeader(
            title: tr('资产与物资'),
            subtitle: tr('按星系与持有位置查看军团资产；物品名称、描述与缩略图随包提供，无需在线请求图片。'),
            actions: [
              if (workspace.isAdmin)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  onPressed: session.busy
                      ? null
                      : () => syncWorkspaceNow(context, ref),
                  icon: const Icon(Icons.cloud_sync_outlined, size: 18),
                  label: Text(tr('立即同步')),
                ),
            ],
          ),
          const SizedBox(height: 22),
          groupsAsync.when(
            loading: () => const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: SkeletonBox(height: 280, radius: 24)),
                SizedBox(width: 22),
                Expanded(
                  child: Column(
                    children: [
                      SkeletonBox(height: 120, radius: 20),
                      SizedBox(height: 14),
                      SkeletonBox(height: 120, radius: 20),
                    ],
                  ),
                ),
              ],
            ),
            error: (error, stack) => GlassPanel(
              padding: const EdgeInsets.all(8),
              radius: 20,
              child: EmptyState(
                icon: Icons.error_outline_rounded,
                title: tr('资产读取失败'),
                message: error is HostApiException
                    ? error.message
                    : tr('资产读取失败，请稍后重试。'),
                action: TextButton(
                  onPressed: () => ref.invalidate(assetGroupsProvider),
                  child: Text(tr('重试')),
                ),
              ),
            ),
            data: (groups) {
              if (groups == null) {
                return GlassPanel(
                  padding: const EdgeInsets.all(8),
                  radius: 20,
                  child: EmptyState(
                    icon: Icons.lock_outline_rounded,
                    title: tr('资产与物资'),
                  ),
                );
              }
              if (groups.totalItems == 0) {
                return GlassPanel(
                  padding: const EdgeInsets.all(8),
                  radius: 20,
                  child: EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: tr('还没有同步到军团资产'),
                    message: tr('授权军团数据并执行一次同步后，这里会显示按星系分类的资产概览。'),
                    action: workspace.isAdmin
                        ? TextButton(
                            onPressed: session.busy
                                ? null
                                : () => syncWorkspaceNow(context, ref),
                            child: Text(tr('立即同步')),
                          )
                        : null,
                  ),
                );
              }
              return _DesktopTwoColumn(
                leftFlex: 5,
                rightFlex: 7,
                left: _AssetValuePanel(groups: groups),
                right: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FeatureTile(
                      icon: Icons.public_rounded,
                      color: AppColors.accent,
                      title: tr('按星系浏览'),
                      subtitle: trf('{0} 个星系 · {1} 个位置', [
                        groups.systems.length,
                        groups.distinctLocations,
                      ]),
                      onTap: () =>
                          _pushScreen(context, const AssetSystemsScreen()),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final search = _FeatureTile(
                          icon: Icons.manage_search_rounded,
                          color: AppColors.secondary,
                          title: tr('搜索物品'),
                          subtitle: tr('中文 / English'),
                          onTap: () =>
                              _pushScreen(context, const AssetSearchScreen()),
                        );
                        final events = _FeatureTile(
                          icon: Icons.timeline_rounded,
                          color: AppColors.amber,
                          title: tr('最近资产变动'),
                          subtitle: tr('增加、移除与变化'),
                          onTap: () =>
                              _pushScreen(context, const AssetEventsScreen()),
                        );
                        if (constraints.maxWidth < 440) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              search,
                              const SizedBox(height: 14),
                              events,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: 14),
                            Expanded(child: events),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AssetValuePanel extends StatelessWidget {
  const _AssetValuePanel({required this.groups});

  final HostAssetGroups groups;

  @override
  Widget build(BuildContext context) {
    final total = groups.totalItems;
    final ratio = total <= 0
        ? 0.0
        : (groups.valuedItems / total).clamp(0.0, 1.0);
    return GlassPanel(
      padding: const EdgeInsets.all(22),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(
                icon: Icons.trending_up_rounded,
                color: AppColors.amber,
                size: 30,
                radius: 9,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  tr('预估资产价值'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Pill(
                label: tr('Jita 卖单最低价'),
                color: AppColors.textMuted,
                dimmed: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: AnimatedNumber(
              value: groups.estimatedValue,
              format: (value) => formatIsk(value.toString()),
              style: const TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.1,
                height: 1.08,
              ),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 7,
                backgroundColor: AppColors.surfaceHigh,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  trf('已估值 {0} / {1} 条{2}', [
                    groups.valuedItems,
                    groups.totalItems,
                    groups.unvaluedItems > 0
                        ? trf(' · {0} 条暂无价格', [groups.unvaluedItems])
                        : '',
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                groups.pricesFetchedAt == null
                    ? tr('尚未获取价格数据。')
                    : trf('价格更新于 {0}', [
                        formatRelative(groups.pricesFetchedAt),
                      ]),
                maxLines: 1,
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          const Divider(height: 30),
          Row(
            children: [
              Expanded(
                child: _MiniStat(label: tr('资产条目'), value: total),
              ),
              Container(width: 0.8, height: 32, color: AppColors.hairline),
              Expanded(
                child: _MiniStat(label: tr('类型'), value: groups.distinctTypes),
              ),
              Container(width: 0.8, height: 32, color: AppColors.hairline),
              Expanded(
                child: _MiniStat(
                  label: tr('位置'),
                  value: groups.distinctLocations,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedNumber(
          value: value.toDouble(),
          format: (animated) => '${animated.round()}',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.985,
      child: GlassPanel(
        padding: const EdgeInsets.all(18),
        radius: 20,
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 44, radius: 13),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              size: 21,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Finance
// ---------------------------------------------------------------------------

class DesktopFinanceTab extends ConsumerWidget {
  const DesktopFinanceTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();

    final walletsAsync = ref.watch(walletsProvider);
    final divisions =
        ref.watch(divisionsProvider).asData?.value ?? const <HostDivision>[];
    final walletNames = {
      for (final division in divisions)
        if (division.kind == 'wallet' && division.name.trim().isNotEmpty)
          division.division: division.name,
    };

    return DesktopPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopHeader(
            title: tr('军团钱包'),
            subtitle: tr(
              '余额、最近 30 天流水与市场交易来自 EVE 军团钱包分栏，只有拥有 Accountant / Junior Accountant 游戏角色的成员可见。',
            ),
          ),
          const SizedBox(height: 22),
          walletsAsync.when(
            loading: () => const _DesktopTwoColumn(
              leftFlex: 5,
              rightFlex: 7,
              left: SkeletonBox(height: 260, radius: 24),
              right: SkeletonBox(height: 260, radius: 20),
            ),
            error: (error, stack) => GlassPanel(
              padding: const EdgeInsets.all(8),
              radius: 20,
              child: EmptyState(
                icon: Icons.error_outline_rounded,
                title: tr('钱包数据读取失败'),
                message: error is HostApiException
                    ? error.message
                    : tr('主机暂时没有响应。'),
                action: TextButton(
                  onPressed: () => ref.invalidate(walletsProvider),
                  child: Text(tr('重试')),
                ),
              ),
            ),
            data: (wallets) {
              if (wallets.isEmpty) {
                return GlassPanel(
                  padding: const EdgeInsets.all(8),
                  radius: 20,
                  child: EmptyState(
                    icon: Icons.account_balance_wallet_outlined,
                    title: tr('还没有同步到钱包余额。授权军团数据并等待主机同步后，这里会出现分栏余额。'),
                  ),
                );
              }
              var total = 0.0;
              for (final wallet in wallets) {
                total += double.tryParse(wallet.balance) ?? 0;
              }
              final latest = wallets
                  .map((wallet) => wallet.syncedAt)
                  .reduce((a, b) => a.isAfter(b) ? a : b);

              return _DesktopTwoColumn(
                leftFlex: 5,
                rightFlex: 7,
                left: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WalletHeroPanel(
                      total: total,
                      latest: latest,
                      divisions: wallets.length,
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final ledger = _FeatureTile(
                          icon: Icons.receipt_long_outlined,
                          color: AppColors.accent,
                          title: tr('钱包流水'),
                          subtitle: tr('最近 30 天'),
                          onTap: () =>
                              _pushScreen(context, const WalletLedgerScreen()),
                        );
                        final trades = _FeatureTile(
                          icon: Icons.sell_outlined,
                          color: AppColors.secondary,
                          title: tr('市场交易'),
                          subtitle: tr('最近 30 天'),
                          onTap: () => _pushScreen(
                            context,
                            const WalletTransactionsScreen(),
                          ),
                        );
                        if (constraints.maxWidth < 420) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ledger,
                              const SizedBox(height: 14),
                              trades,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: ledger),
                            const SizedBox(width: 14),
                            Expanded(child: trades),
                          ],
                        );
                      },
                    ),
                  ],
                ),
                right: GlassPanel(
                  padding: const EdgeInsets.all(20),
                  radius: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PanelHeading(
                        title: tr('钱包分栏'),
                        trailing: Text(
                          trf('{0} 个分栏', [wallets.length]),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 560
                              ? 3
                              : constraints.maxWidth >= 330
                              ? 2
                              : 1;
                          const gap = 12.0;
                          final width =
                              (constraints.maxWidth - gap * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final wallet in wallets)
                                SizedBox(
                                  width: width,
                                  child: _DivisionCard(
                                    wallet: wallet,
                                    name: walletNames[wallet.division],
                                    total: total,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WalletHeroPanel extends StatelessWidget {
  const _WalletHeroPanel({
    required this.total,
    required this.latest,
    required this.divisions,
  });

  final double total;
  final DateTime latest;
  final int divisions;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            color: Color(0x22000000),
            blurRadius: 24,
            offset: Offset(0, 9),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -60,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.055),
              ),
            ),
          ),
          Positioned(
            right: 60,
            bottom: -100,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.amber.withValues(alpha: 0.16),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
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
                        Icons.account_balance_wallet_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        tr('军团钱包余额合计'),
                        style: const TextStyle(
                          color: Color(0xFFD1D1D6),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: AnimatedNumber(
                    value: total,
                    format: (value) => formatIsk(value.toString()),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 42,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.2,
                      height: 1.06,
                    ),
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
                      child: Text(
                        trf('最近同步 {0}', [formatRelative(latest)]),
                        style: const TextStyle(
                          color: Color(0xFFA1A1A6),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      trf('{0} 个分栏', [divisions]),
                      style: const TextStyle(
                        color: Color(0xFFA1A1A6),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DivisionCard extends StatelessWidget {
  const _DivisionCard({
    required this.wallet,
    required this.name,
    required this.total,
  });

  final HostWallet wallet;
  final String? name;
  final double total;

  @override
  Widget build(BuildContext context) {
    final balance = double.tryParse(wallet.balance) ?? 0;
    final share = total.abs() <= 0 ? 0.0 : (balance / total).clamp(0.0, 1.0);
    return SizedBox(
      height: 88,
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
        radius: 16,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: share.toDouble()),
                duration: const Duration(milliseconds: 850),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: value,
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: AppColors.amber.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${wallet.division}',
                        style: const TextStyle(
                          color: AppColors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name ?? trf('钱包分栏 {0}', [wallet.division]),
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
                const Spacer(),
                Text(
                  formatIsk(wallet.balance),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// More / profile
// ---------------------------------------------------------------------------

class DesktopMoreTab extends ConsumerWidget {
  const DesktopMoreTab({super.key});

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
        _DesktopLinkTile(
          icon: Icons.manage_accounts_outlined,
          color: AppColors.secondary,
          title: tr('工作区管理'),
          subtitle: tr('邀请管理员、成员与例外授权'),
          onTap: room.busy
              ? null
              : () => _pushScreen(context, const WorkspaceAdminScreen()),
        ),
      if (canDirectory)
        _DesktopLinkTile(
          icon: Icons.workspace_premium_outlined,
          color: AppColors.amber,
          title: tr('军团资料'),
          subtitle: tr('头衔定义、机库与钱包分栏'),
          onTap: room.busy
              ? null
              : () => _pushScreen(context, const CorpDirectoryScreen()),
        ),
      if (workspace.canView('structures'))
        _DesktopLinkTile(
          icon: Icons.apartment_outlined,
          color: AppColors.success,
          title: tr('建筑与燃料'),
          subtitle: tr('建筑状态与燃料到期预警'),
          onTap: room.busy
              ? null
              : () => _pushScreen(context, const StructuresScreen()),
        ),
      _DesktopLinkTile(
        icon: Icons.hub_outlined,
        color: AppColors.secondary,
        title: tr('数据源'),
        subtitle: authzCount == null
            ? tr('授权我的角色作为数据源')
            : trf('{0} 个数据权限', [authzCount]),
        onTap: room.busy
            ? null
            : () => _pushScreen(context, const DataSourcesScreen()),
      ),
      if (!services.isWeb)
        _DesktopLinkTile(
          icon: Icons.dns_outlined,
          color: AppColors.accent,
          title: tr('主机管理'),
          subtitle: remote != null ? tr('SSH 远程主机') : tr('本机嵌入主机'),
          onTap: room.busy
              ? null
              : () => _pushScreen(context, const HostManagerScreen()),
        ),
    ];

    return DesktopPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopHeader(title: tr('我的'), subtitle: tr('当前身份、角色权限、语言与主机入口。')),
          const SizedBox(height: 22),
          GlassPanel(
            padding: const EdgeInsets.all(22),
            radius: 24,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final identity = Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.line, width: 0.8),
                      ),
                      child: EvePortrait(
                        characterId: workspace.activeCharacterId,
                        size: 80,
                        borderRadius: BorderRadius.circular(40),
                      ),
                    ),
                    const SizedBox(width: 18),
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
                          const SizedBox(height: 2),
                          Text(
                            activeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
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
                );
                final workspaceBlock = Row(
                  children: [
                    TickerBadge(
                      ticker: workspace.ticker,
                      corporationId: workspace.corporationId,
                      size: 48,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('军团工作区'),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            workspace.corporationName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            workspace.isAdmin
                                ? trf('{0} · 工作区管理员', [workspace.ticker])
                                : trf('{0} · 游戏角色授权', [workspace.ticker]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                if (constraints.maxWidth < 640) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      identity,
                      const SizedBox(height: 18),
                      const Divider(height: 1),
                      const SizedBox(height: 16),
                      workspaceBlock,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 6, child: identity),
                    Container(
                      width: 0.8,
                      height: 64,
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      color: AppColors.hairline,
                    ),
                    Expanded(flex: 4, child: workspaceBlock),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          _DesktopTwoColumn(
            leftFlex: 5,
            rightFlex: 7,
            left: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassPanel(
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                  radius: 20,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final title = Row(
                        children: [
                          const IconTile(
                            icon: Icons.translate_rounded,
                            color: AppColors.accent,
                            size: 38,
                            radius: 11,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('语言'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tr('中文 / English'),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                      final selector = AppSegmented<AppLanguage>(
                        height: 36,
                        fontSize: 12.5,
                        selected: language,
                        onChanged: (value) => ref
                            .read(appLanguageProvider.notifier)
                            .setLanguage(value),
                        segments: const [
                          AppSegment(value: AppLanguage.zh, label: '中文'),
                          AppSegment(value: AppLanguage.en, label: 'EN'),
                        ],
                      );
                      if (constraints.maxWidth < 380) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            const SizedBox(height: 12),
                            selector,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: title),
                          const SizedBox(width: 12),
                          SizedBox(width: 176, child: selector),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                GlassPanel(
                  padding: const EdgeInsets.all(14),
                  radius: 18,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final refreshButton = OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        onPressed: room.busy
                            ? null
                            : () => refreshSessionAndWorkspace(context, ref),
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: Text(tr('刷新角色与权限')),
                      );
                      final logoutButton = OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFF1F0),
                          foregroundColor: AppColors.danger,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        onPressed: room.busy
                            ? null
                            : () => _logout(context, ref),
                        icon: const Icon(Icons.logout_rounded, size: 17),
                        label: Text(tr('退出登录')),
                      );
                      if (constraints.maxWidth < 380) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            refreshButton,
                            const SizedBox(height: 10),
                            logoutButton,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: refreshButton),
                          const SizedBox(width: 12),
                          Expanded(child: logoutButton),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    'EVE Legion ${AppConfig.appVersion}',
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
            right: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassPanel(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  radius: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _PanelHeading(title: tr('快捷入口')),
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 560 ? 2 : 1;
                          final rows = <Widget>[];
                          for (var i = 0; i < menu.length; i += columns) {
                            rows.add(
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var j = 0; j < columns; j++) ...[
                                    if (j > 0) const SizedBox(width: 10),
                                    Expanded(
                                      child: i + j < menu.length
                                          ? menu[i + j]
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ],
                              ),
                            );
                            if (i + columns < menu.length) {
                              rows.add(const Divider(height: 1));
                            }
                          }
                          return Column(children: rows);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassPanel(
                  padding: const EdgeInsets.all(18),
                  radius: 20,
                  child: Row(
                    children: [
                      const IconTile(
                        icon: Icons.dns_outlined,
                        color: AppColors.accent,
                        size: 38,
                        radius: 11,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              services.hostModeLabel,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              services.footerHostLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Pill(
                        label: 'v${AppConfig.appVersion}',
                        color: AppColors.textMuted,
                        dimmed: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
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

// ---------------------------------------------------------------------------
// Desktop login page
// ---------------------------------------------------------------------------

class DesktopWelcomeScreen extends ConsumerWidget {
  const DesktopWelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(appServicesProvider);
    final session = ref.watch(sessionControllerProvider);
    final configured = services.config.hasEveClientId;
    final language = ref.watch(appLanguageProvider);

    final features = <(IconData, String)>[
      (Icons.groups_rounded, tr('军团成员')),
      (Icons.inventory_2_rounded, tr('资产与物资')),
      (Icons.account_balance_wallet_rounded, tr('军团钱包')),
      (Icons.apartment_rounded, tr('建筑与燃料')),
      (Icons.notifications_none_rounded, tr('系统告警')),
    ];

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < AppLayout.desktopBreakpoint) {
              return const SizedBox.shrink();
            }
            return Row(
              children: [
                Expanded(
                  flex: 11,
                  child: ColoredBox(
                    color: AppColors.ink,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(56, 44, 48, 40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const BrandMark(size: 42),
                              const SizedBox(width: 13),
                              const Text(
                                'EVE Legion',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          const Text(
                            'EVE Legion',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 46,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.6,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            tr('军团管理系统'),
                            style: const TextStyle(
                              color: Color(0xFFD1D1D6),
                              fontSize: 21,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 22),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Text(
                              tr('把军团资产、成员与财务装进指挥舱。\n真实 ESI，本机优先，数据由你的游戏角色决定。'),
                              style: const TextStyle(
                                color: Color(0xFFA1A1A6),
                                fontSize: 14.5,
                                height: 1.65,
                              ),
                            ),
                          ),
                          const SizedBox(height: 30),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final feature in features)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.07),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.09,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        feature.$1,
                                        size: 16,
                                        color: const Color(0xFFD1D1D6),
                                      ),
                                      const SizedBox(width: 7),
                                      Text(
                                        feature.$2,
                                        style: const TextStyle(
                                          color: Color(0xFFE5E5EA),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            'EVE Legion ${AppConfig.appVersion}',
                            style: const TextStyle(
                              color: Color(0xFF6E6E73),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(48),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: AppColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    services.hostModeLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 136,
                                  child: AppSegmented<AppLanguage>(
                                    height: 32,
                                    fontSize: 12,
                                    selected: language,
                                    onChanged: (value) => ref
                                        .read(appLanguageProvider.notifier)
                                        .setLanguage(value),
                                    segments: const [
                                      AppSegment(
                                        value: AppLanguage.zh,
                                        label: '中文',
                                      ),
                                      AppSegment(
                                        value: AppLanguage.en,
                                        label: 'EN',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 46),
                            Text(
                              tr('使用 EVE 账号登录'),
                              style: const TextStyle(
                                fontSize: 29,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.7,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              tr(
                                '登录页面由 EVE Online 官方提供。EVE Legion 不会读取或保存你的 EVE 密码；只保存你授权后主机可使用的访问凭据。',
                              ),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 13.5,
                                height: 1.6,
                              ),
                            ),
                            const SizedBox(height: 26),
                            if (session.error != null) ...[
                              SessionErrorBanner(
                                message: session.error!,
                                onDismiss: () => ref
                                    .read(sessionControllerProvider.notifier)
                                    .clearError(),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (!configured) ...[
                              const _DesktopConfigHint(),
                              const SizedBox(height: 14),
                            ],
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 54),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onPressed: session.busy || !configured
                                  ? null
                                  : () => ref
                                        .read(
                                          sessionControllerProvider.notifier,
                                        )
                                        .loginWithEve(),
                              icon: session.busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.login_rounded, size: 19),
                              label: Text(
                                session.busy
                                    ? tr('正在连接 EVE…')
                                    : tr('使用 EVE 账号登录'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              onPressed: () => _pushScreen(
                                context,
                                const HostManagerScreen(),
                              ),
                              icon: const Icon(Icons.dns_outlined, size: 18),
                              label: Text(
                                services.isRemoteActive
                                    ? trf('远程主机 · {0}', [
                                        services.activeHostLabel,
                                      ])
                                    : tr('当前本机主机 · 连接远程主机'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 13,
                                  color: AppColors.textFaint,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    tr(
                                      '登录页由 EVE Online 官方提供，EVE Legion 不会接触你的密码',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.textFaint,
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 36),
                            Text(
                              services.footerHostLabel,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'EVE Legion ${AppConfig.appVersion}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DesktopConfigHint extends StatelessWidget {
  const _DesktopConfigHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFE2B0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 16, color: AppColors.amber),
              const SizedBox(width: 7),
              Text(
                tr('尚未配置 EVE 开发者应用'),
                style: const TextStyle(
                  color: Color(0xFF8A5200),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          SelectableText(
            tr(
              '构建时加入 --dart-define=EVE_CLIENT_ID=<你的 client id>。\n同时在 EVE 开发者后台登记回调：eveauthlegion://sso/callback',
            ),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              height: 1.5,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
