import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../desktop/desktop_pages.dart';
import '../screens/asset_explorer_screens.dart';
import '../widgets/atoms.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

/// Assets overview: everything needed at a glance fits on one screen. Long
/// system/location/item lists open in dedicated paginated windows.
class AssetsTab extends ConsumerWidget {
  const AssetsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('assets')) {
      return ModuleLocked(title: tr('资产与物资'), roles: workspace.gameRoles);
    }
    if (AppLayout.isDesktop(context)) {
      return const DesktopAssetsTab();
    }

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

    return SpaceBackdrop(
      child: FixedTabBody(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Reveal(
              index: 0,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('资产与物资'),
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                  ),
                  if (workspace.isAdmin)
                    IconButton(
                      tooltip: tr('同步资产'),
                      onPressed: session.busy
                          ? null
                          : () => syncWorkspaceNow(context, ref),
                      icon: const Icon(Icons.cloud_sync_outlined, size: 20),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 1),
            Reveal(
              index: 1,
              child: Text(
                tr('按星系与持有位置查看军团资产；物品名称、描述与缩略图随包提供，无需在线请求图片。'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 10),
            groupsAsync.when(
              loading: () => const Column(
                children: [
                  SkeletonBox(width: double.infinity, height: 170, radius: 24),
                  SizedBox(height: 10),
                  SkeletonBox(width: double.infinity, height: 48, radius: 16),
                  SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: SkeletonBox(height: 62, radius: 18)),
                      SizedBox(width: 10),
                      Expanded(child: SkeletonBox(height: 62, radius: 18)),
                    ],
                  ),
                ],
              ),
              error: (error, stack) => GlassPanel(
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
                    child: EmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: tr('资产与物资'),
                    ),
                  );
                }
                if (groups.totalItems == 0) {
                  return GlassPanel(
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
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Reveal(index: 2, child: _AssetsSummaryCard(groups: groups)),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 3,
                      child: _SystemEntryButton(
                        systems: groups.systems.length,
                        locations: groups.distinctLocations,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AssetSystemsScreen(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 4,
                      child: Row(
                        children: [
                          Expanded(
                            child: _EntryTile(
                              icon: Icons.manage_search_rounded,
                              color: AppColors.accent,
                              title: tr('搜索物品'),
                              subtitle: tr('中文 / English'),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AssetSearchScreen(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _EntryTile(
                              icon: Icons.timeline_rounded,
                              color: AppColors.secondary,
                              title: tr('最近资产变动'),
                              subtitle: tr('增加、移除与变化'),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AssetEventsScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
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
  }
}

class _AssetsSummaryCard extends StatelessWidget {
  const _AssetsSummaryCard({required this.groups});

  final HostAssetGroups groups;

  @override
  Widget build(BuildContext context) {
    final total = groups.totalItems;
    final ratio = total <= 0
        ? 0.0
        : (groups.valuedItems / total).clamp(0.0, 1.0);
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(
                icon: Icons.trending_up_rounded,
                color: AppColors.amber,
                size: 26,
                radius: 8,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  tr('预估资产价值'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12.5,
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
          const SizedBox(height: 6),
          AnimatedNumber(
            value: groups.estimatedValue,
            format: (value) => formatIsk(value.toString()),
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              height: 1.12,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: AppColors.surfaceHigh,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 5),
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
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                groups.pricesFetchedAt == null
                    ? tr('尚未获取价格数据。')
                    : trf('价格更新于 {0}', [
                        formatRelative(groups.pricesFetchedAt),
                      ]),
                maxLines: 1,
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: _CompactMetric(label: tr('资产条目'), value: total),
              ),
              Container(width: 0.8, height: 26, color: AppColors.hairline),
              Expanded(
                child: _CompactMetric(
                  label: tr('类型'),
                  value: groups.distinctTypes,
                ),
              ),
              Container(width: 0.8, height: 26, color: AppColors.hairline),
              Expanded(
                child: _CompactMetric(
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

class _CompactMetric extends StatelessWidget {
  const _CompactMetric({required this.label, required this.value});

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
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
      ],
    );
  }
}

class _SystemEntryButton extends StatelessWidget {
  const _SystemEntryButton({
    required this.systems,
    required this.locations,
    required this.onTap,
  });

  final int systems;
  final int locations;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1C1C1E), Color(0xFF0A0A0B)],
          ),
          borderRadius: BorderRadius.circular(17),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.public_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('按星系浏览'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              trf('{0} 个星系 · {1} 个位置', [systems, locations]),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.68),
                fontSize: 11.5,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right_rounded,
              color: Colors.white.withValues(alpha: 0.72),
              size: 19,
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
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
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
        radius: 18,
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 32, radius: 10),
            const SizedBox(width: 8),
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
                      letterSpacing: -0.1,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}
