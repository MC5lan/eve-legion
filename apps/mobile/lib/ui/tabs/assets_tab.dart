import 'dart:async';

import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class AssetsTab extends ConsumerStatefulWidget {
  const AssetsTab({super.key});

  @override
  ConsumerState<AssetsTab> createState() => _AssetsTabState();
}

class _AssetsTabState extends ConsumerState<AssetsTab> {
  static const _pageSize = 100;

  WorkspaceAccess? _loadedWorkspace;
  List<HostAsset> _items = <HostAsset>[];
  HostAssetPage? _page;
  bool _loading = false;
  bool _loadingMore = false;
  bool _exhausted = false;
  bool _reloadScheduled = false;
  String? _error;
  int _serial = 0;

  bool get _hasMore =>
      _page != null && !_exhausted && _items.length < (_page?.totalItems ?? 0);

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('assets')) {
      return ModuleLocked(title: '资产与物资', roles: workspace.gameRoles);
    }

    final events =
        ref.watch(assetEventsProvider).asData?.value ??
        const <HostAssetEvent>[];
    final hangarNames = {
      for (final division
          in ref.watch(divisionsProvider).asData?.value ??
              const <HostDivision>[])
        if (division.kind == 'hangar' && division.name.trim().isNotEmpty)
          division.division: division.name,
    };

    ref.listen<AsyncValue<List<SyncResourceStatus>>>(syncStatusProvider, (
      previous,
      next,
    ) {
      if (previous != null && next.hasValue && !next.isLoading) {
        _scheduleReload();
      }
    });

    if (!identical(_loadedWorkspace, workspace)) {
      _loadedWorkspace = workspace;
      _items = <HostAsset>[];
      _page = null;
      _error = null;
      _loading = false;
      _loadingMore = false;
      _exhausted = false;
      _serial++;
      _scheduleReload();
    }

    final total = _page?.totalItems ?? 0;
    final showInitialSpinner = _loading && _items.isEmpty && _error == null;
    final showEmpty = _page != null && total == 0 && _error == null;

    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: AppColors.surfaceHigh,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('ASSETS'),
                  const SizedBox(height: 7),
                  const Text(
                    '资产与物资',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    '军团资产快照，包含物品名称、位置、数量与分栏。名称来自主机缓存的 ESI 名称，估值来自 Fuzzwork Jita 聚合价。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  if (workspace.isAdmin) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _loading || session.busy
                            ? null
                            : () => syncWorkspaceNow(context, ref),
                        icon: const Icon(Icons.cloud_sync_outlined, size: 17),
                        label: const Text('同步资产'),
                      ),
                    ),
                  ],
                  if (_loading && _items.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(minHeight: 2),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _ErrorPanel(error: _error!, onRetry: _reload),
                  ],
                  if (_page != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _AssetMetric(
                            label: '资产条目',
                            value: '${_page!.totalItems}',
                            icon: Icons.inventory_2_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _AssetMetric(
                            label: '类型',
                            value: '${_page!.distinctTypes}',
                            icon: Icons.category_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _AssetMetric(
                            label: '位置',
                            value: '${_page!.distinctLocations}',
                            icon: Icons.place_outlined,
                          ),
                        ),
                      ],
                    ),
                    if (_page!.totalItems > 0) ...[
                      const SizedBox(height: 12),
                      _ValuationPanel(page: _page!),
                    ],
                  ],
                  if (events.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.timeline_rounded,
                                size: 17,
                                color: AppColors.accent,
                              ),
                              SizedBox(width: 8),
                              Text(
                                '最近资产变动',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          for (final event in events.take(5))
                            _AssetEventRow(event),
                        ],
                      ),
                    ),
                  ],
                  if (_items.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '显示 ${_items.length} / ${_page?.totalItems ?? _items.length} 条',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Text(
                          '按类型排序',
                          style: TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (showEmpty) ...[
                    const SizedBox(height: 4),
                    const GlassPanel(
                      child: Text(
                        '还没有同步到军团资产。授权数据后由主机同步；资产列表会显示物品名称、位置与数量。',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (showInitialSpinner)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_items.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              sliver: SliverList.builder(
                itemCount: _items.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _AssetTile(
                    asset: _items[index],
                    hangarNames: hangarNames,
                  ),
                ),
              ),
            ),
          if (_items.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (_loadingMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (_hasMore)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _loading ? null : _loadMore,
                          icon: const Icon(Icons.expand_more_rounded, size: 19),
                          label: const Text('加载更多资产'),
                        ),
                      )
                    else
                      const Text(
                        '已显示全部资产',
                        style: TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 10.5,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _scheduleReload() {
    if (_reloadScheduled) return;
    _reloadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reloadScheduled = false;
      if (mounted) unawaited(_reload());
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(assetEventsProvider);
    await _reload();
  }

  Future<void> _reload() async {
    final workspace = _loadedWorkspace;
    if (workspace == null) return;
    final serial = ++_serial;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
      });
    }
    try {
      final page = await ref
          .read(appServicesProvider)
          .host
          .assets(workspace.id, limit: _pageSize);
      if (!mounted ||
          serial != _serial ||
          !identical(_loadedWorkspace, workspace)) {
        return;
      }
      setState(() {
        _items = List<HostAsset>.of(page.items);
        _page = page;
        _loading = false;
        _loadingMore = false;
        _error = null;
        _exhausted = page.items.length >= page.totalItems || page.items.isEmpty;
      });
    } on Object catch (error) {
      if (!mounted ||
          serial != _serial ||
          !identical(_loadedWorkspace, workspace)) {
        return;
      }
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = _describeError(error);
      });
    }
  }

  Future<void> _loadMore() async {
    final workspace = _loadedWorkspace;
    final page = _page;
    if (workspace == null ||
        page == null ||
        _loading ||
        _loadingMore ||
        _exhausted) {
      return;
    }
    if (_items.length >= page.totalItems) {
      setState(() => _exhausted = true);
      return;
    }
    final serial = _serial;
    setState(() => _loadingMore = true);
    try {
      final next = await ref
          .read(appServicesProvider)
          .host
          .assets(workspace.id, limit: _pageSize, offset: _items.length);
      if (!mounted ||
          serial != _serial ||
          !identical(_loadedWorkspace, workspace)) {
        return;
      }
      setState(() {
        _items = [..._items, ...next.items];
        _page = next;
        _loadingMore = false;
        _exhausted = next.items.isEmpty || _items.length >= next.totalItems;
      });
    } on Object catch (error) {
      if (!mounted ||
          serial != _serial ||
          !identical(_loadedWorkspace, workspace)) {
        return;
      }
      setState(() => _loadingMore = false);
      _showMessage(_describeError(error));
    }
  }

  String _describeError(Object error) {
    if (error is HostApiException) return error.message;
    return '资产读取失败，请稍后重试。';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ValuationPanel extends StatelessWidget {
  const _ValuationPanel({required this.page});

  final HostAssetPage page;

  @override
  Widget build(BuildContext context) {
    final hasPrices = page.pricesFetchedAt != null && page.valuedItems > 0;
    return GlassPanel(
      glowColor: AppColors.amber,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.trending_up_rounded, size: 18, color: AppColors.amber),
              SizedBox(width: 8),
              Text(
                '预估资产价值',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              Spacer(),
              Text(
                'Jita 卖单最低价',
                style: TextStyle(color: AppColors.textFaint, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            hasPrices ? formatIsk(page.estimatedValue.toString()) : '—',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '已估值 ${page.valuedItems} / ${page.totalItems} 条'
            '${page.unvaluedItems > 0 ? ' · ${page.unvaluedItems} 条暂无价格' : ''}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 4),
          Text(
            page.pricesFetchedAt == null
                ? '尚未获取价格数据。'
                : '价格更新于 ${formatRelative(page.pricesFetchedAt)}。蓝图拷贝按原物品类型估算，估值仅供参考。',
            style: const TextStyle(
              color: AppColors.textFaint,
              fontSize: 10.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssetMetric extends StatelessWidget {
  const _AssetMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.accent),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.error, required this.onRetry});

  final String error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '资产读取失败',
            style: TextStyle(
              color: AppColors.danger,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => unawaited(onRetry()),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

class _AssetEventRow extends StatelessWidget {
  const _AssetEventRow(this.event);

  final HostAssetEvent event;

  @override
  Widget build(BuildContext context) {
    final color = switch (event.eventType) {
      'added' => AppColors.success,
      'removed' => AppColors.danger,
      _ => AppColors.amber,
    };
    final icon = switch (event.eventType) {
      'added' => Icons.add_circle_outline_rounded,
      'removed' => Icons.remove_circle_outline_rounded,
      _ => Icons.change_circle_outlined,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '${event.typeName ?? (event.typeId == null ? '未知物品' : '类型 #${event.typeId}')} ${eventLabel(event.eventType)}',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _AssetTile extends StatelessWidget {
  const _AssetTile({required this.asset, required this.hangarNames});

  final HostAsset asset;
  final Map<int, String> hangarNames;

  @override
  Widget build(BuildContext context) {
    final typeName = asset.typeName?.isNotEmpty == true
        ? asset.typeName!
        : '类型 #${asset.typeId}';
    final locationName = asset.locationName?.isNotEmpty == true
        ? asset.locationName!
        : _fallbackLocation(asset);
    return GlassPanel(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              _typeIcon(asset.typeCategory),
              color: AppColors.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        typeName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '×${asset.quantity}',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      size: 13,
                      color: AppColors.textFaint,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        locationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Pill(
                      label: _flagLabel(asset.locationFlag, hangarNames),
                      color: AppColors.textMuted,
                    ),
                    if (asset.estimatedValue != null)
                      Pill(
                        label:
                            '估值 ${formatIsk(asset.estimatedValue!.toString())}',
                        color: AppColors.amber,
                      ),
                    if (asset.isBlueprintCopy == true)
                      const Pill(label: '蓝图拷贝', color: AppColors.amber),
                    if (asset.isSingleton)
                      const Pill(label: '唯一物品', color: AppColors.secondary),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static IconData _typeIcon(String? category) => switch (category) {
    'type' => Icons.inventory_2_outlined,
    'station' => Icons.business_outlined,
    'structure' => Icons.apartment_outlined,
    'solar_system' => Icons.public_rounded,
    _ => Icons.inventory_2_outlined,
  };

  static String _fallbackLocation(HostAsset asset) {
    return switch (asset.locationCategory) {
      'structure' => '建筑 #${asset.locationId}',
      'station' => '空间站 #${asset.locationId}',
      'solar_system' => '星系 #${asset.locationId}',
      'item' => '物品位置 #${asset.locationId}',
      _ => '位置 #${asset.locationId}',
    };
  }

  static String _flagLabel(String flag, Map<int, String> hangarNames) {
    final match = RegExp(r'^CorpSAG(\d+)$').firstMatch(flag);
    if (match != null) {
      final division = int.tryParse(match.group(1)!);
      final name = division == null ? null : hangarNames[division];
      if (name != null) {
        return '军团机库分栏 $division · $name';
      }
    }
    return locationFlagLabel(flag);
  }
}
