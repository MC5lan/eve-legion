import 'dart:async';

import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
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

  final _searchController = TextEditingController();
  Timer? _debounce;

  WorkspaceAccess? _loadedWorkspace;
  List<HostAsset> _items = <HostAsset>[];
  HostAssetPage? _page;
  bool _loading = false;
  bool _loadingMore = false;
  bool _exhausted = false;
  bool _reloadScheduled = false;
  String? _error;
  String _query = '';
  int _serial = 0;

  bool get _hasMore =>
      _page != null && !_exhausted && _items.length < (_page?.totalItems ?? 0);

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('assets')) {
      return ModuleLocked(title: tr('资产与物资'), roles: workspace.gameRoles);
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

    final page = _page;
    final total = page?.totalItems ?? 0;
    final showInitialSpinner = _loading && _items.isEmpty && _error == null;
    final showEmpty = page != null && total == 0 && _error == null;
    final searching = _query.trim().isNotEmpty;

    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: AppColors.surfaceHigh,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          tr('资产与物资'),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      if (workspace.isAdmin)
                        TextButton.icon(
                          onPressed: _loading || session.busy
                              ? null
                              : () => syncWorkspaceNow(context, ref),
                          icon: const Icon(Icons.cloud_sync_outlined, size: 17),
                          label: Text(tr('同步资产')),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr(
                      '军团资产快照，包含物品名称、位置、数量与分栏。名称来自主机缓存的 ESI 名称，估值来自 Fuzzwork Jita 聚合价。',
                    ),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppSearchField(
                    controller: _searchController,
                    hintText: tr('搜索物品名称、位置或 ID'),
                    onChanged: _onSearchChanged,
                  ),
                  if (_loading && _items.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(minHeight: 2),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _ErrorPanel(error: _error!, onRetry: _reload),
                  ],
                  if (page != null) ...[
                    const SizedBox(height: 12),
                    _SummaryCard(page: page, searching: searching),
                  ],
                  if (events.isNotEmpty && !searching) ...[
                    const SizedBox(height: 12),
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('最近资产变动'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          for (final event in events.take(3))
                            _AssetEventRow(event),
                        ],
                      ),
                    ),
                  ],
                  if (_items.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            trf('显示 {0} / {1} 条', [
                              _items.length,
                              page?.totalItems ?? _items.length,
                            ]),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Text(
                          tr('按类型排序'),
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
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
          else if (showEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  icon: searching
                      ? Icons.search_off_rounded
                      : Icons.inventory_2_outlined,
                  title: searching ? tr('没有匹配的资产') : tr('还没有同步到军团资产'),
                  message: searching
                      ? null
                      : tr('还没有同步到军团资产。授权数据后由主机同步；资产列表会显示物品名称、位置与数量。'),
                ),
              ),
            )
          else if (_items.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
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
                          label: Text(tr('加载更多资产')),
                        ),
                      )
                    else
                      Text(
                        tr('已显示全部资产'),
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 11,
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

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_reload(clearItems: true));
    });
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

  String get _effectiveQuery => _query.trim();

  Future<void> _reload({bool clearItems = false}) async {
    final workspace = _loadedWorkspace;
    if (workspace == null) return;
    final serial = ++_serial;
    final query = _effectiveQuery;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        if (clearItems) {
          _items = <HostAsset>[];
          _page = null;
          _exhausted = false;
        }
      });
    }
    try {
      final page = await ref
          .read(appServicesProvider)
          .host
          .assets(workspace.id, limit: _pageSize, q: query);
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
    final query = _effectiveQuery;
    setState(() => _loadingMore = true);
    try {
      final next = await ref
          .read(appServicesProvider)
          .host
          .assets(
            workspace.id,
            limit: _pageSize,
            offset: _items.length,
            q: query,
          );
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
    return tr('资产读取失败，请稍后重试。');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.page, required this.searching});

  final HostAssetPage page;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final hasPrices = page.pricesFetchedAt != null && page.valuedItems > 0;
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Metric(label: tr('资产条目'), value: '${page.totalItems}'),
              ),
              Container(width: 1, height: 28, color: AppColors.line),
              Expanded(
                child: _Metric(label: tr('类型'), value: '${page.distinctTypes}'),
              ),
              Container(width: 1, height: 28, color: AppColors.line),
              Expanded(
                child: _Metric(
                  label: tr('位置'),
                  value: '${page.distinctLocations}',
                ),
              ),
            ],
          ),
          if (!searching && page.totalItems > 0) ...[
            const Divider(height: 22),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('预估资产价值'),
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasPrices
                            ? formatIsk(page.estimatedValue.toString())
                            : '—',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppColors.amber,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                Pill(label: tr('Jita 卖单最低价'), color: AppColors.textFaint),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              trf('已估值 {0} / {1} 条{2}', [
                page.valuedItems,
                page.totalItems,
                page.unvaluedItems > 0
                    ? trf(' · {0} 条暂无价格', [page.unvaluedItems])
                    : '',
              ]),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              page.pricesFetchedAt == null
                  ? tr('尚未获取价格数据。')
                  : trf('价格更新于 {0}。蓝图拷贝按原物品类型估算，估值仅供参考。', [
                      formatRelative(page.pricesFetchedAt),
                    ]),
              style: const TextStyle(
                color: AppColors.textFaint,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      ],
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.error, required this.onRetry});

  final String error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.error_outline_rounded,
      title: tr('资产读取失败'),
      message: error,
      action: TextButton(
        onPressed: () => unawaited(onRetry()),
        child: Text(tr('重试')),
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${event.typeName ?? (event.typeId == null ? tr('未知物品') : trf('类型 #{0}', [event.typeId]))} ${eventLabel(event.eventType)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 11),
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
        : trf('类型 #{0}', [asset.typeId]);
    final locationName = asset.locationName?.isNotEmpty == true
        ? asset.locationName!
        : _fallbackLocation(asset);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EveTypeIcon(
              typeId: asset.typeId,
              size: 42,
              isBlueprintCopy: asset.isBlueprintCopy == true,
              fallback: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _typeIcon(asset.typeCategory),
                  color: AppColors.textMuted,
                  size: 19,
                ),
              ),
            ),
            const SizedBox(width: 10),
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
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 13,
                        color: AppColors.textFaint,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          locationName,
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
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _flagLabel(asset.locationFlag, hangarNames),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      if (asset.estimatedValue != null)
                        Text(
                          trf('估值 {0}', [
                            formatIsk(asset.estimatedValue!.toString()),
                          ]),
                          style: const TextStyle(
                            color: AppColors.amber,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  if (asset.isBlueprintCopy == true || asset.isSingleton) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        if (asset.isBlueprintCopy == true)
                          Pill(label: tr('蓝图拷贝'), color: AppColors.amber),
                        if (asset.isSingleton)
                          Pill(label: tr('唯一物品'), color: AppColors.secondary),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _typeIcon(String? category) => switch (category) {
    'station' => Icons.business_outlined,
    'structure' => Icons.apartment_outlined,
    'solar_system' => Icons.public_rounded,
    _ => Icons.inventory_2_outlined,
  };

  static String _fallbackLocation(HostAsset asset) {
    return switch (asset.locationCategory) {
      'structure' => trf('建筑 #{0}', [asset.locationId]),
      'station' => trf('空间站 #{0}', [asset.locationId]),
      'solar_system' => trf('星系 #{0}', [asset.locationId]),
      'item' => trf('物品位置 #{0}', [asset.locationId]),
      _ => trf('位置 #{0}', [asset.locationId]),
    };
  }

  static String _flagLabel(String flag, Map<int, String> hangarNames) {
    final match = RegExp(r'^CorpSAG(\d+)$').firstMatch(flag);
    if (match != null) {
      final division = int.tryParse(match.group(1)!);
      final name = division == null ? null : hangarNames[division];
      if (name != null) {
        return trf('军团机库分栏 {0} · {1}', [division, name]);
      }
    }
    return locationFlagLabel(flag);
  }
}
