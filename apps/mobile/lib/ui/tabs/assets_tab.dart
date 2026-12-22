import 'dart:async';

import 'package:eve_client/eve_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/asset_location_screen.dart';
import '../widgets/asset_tile.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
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
  String _query = '';
  String? _workspaceId;

  // Grouped overview (solar system -> holding location).
  HostAssetGroups? _groups;
  bool _groupsLoading = false;
  String? _groupsError;
  int _groupsSerial = 0;
  final Set<String> _expandedSystems = <String>{};

  // Flat search results across all assets.
  List<HostAsset> _items = <HostAsset>[];
  HostAssetPage? _page;
  bool _loading = false;
  bool _loadingMore = false;
  bool _exhausted = false;
  String? _error;
  int _serial = 0;
  bool _refreshScheduled = false;

  bool get _hasMore {
    final page = _page;
    return page != null && !_exhausted && _items.length < page.totalItems;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _syncWorkspace(WorkspaceAccess workspace) {
    if (_workspaceId == workspace.id) return;
    _workspaceId = workspace.id;
    _debounce?.cancel();
    _query = '';
    _groups = null;
    _groupsLoading = false;
    _groupsError = null;
    _groupsSerial++;
    _expandedSystems.clear();
    _items = <HostAsset>[];
    _page = null;
    _loading = false;
    _loadingMore = false;
    _exhausted = false;
    _error = null;
    _serial++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_searchController.text.isNotEmpty) _searchController.clear();
      unawaited(_loadGroups());
    });
  }

  void _scheduleSyncRefresh() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted) return;
      ref.invalidate(assetEventsProvider);
      if (_query.trim().isNotEmpty) {
        unawaited(_loadSearch(clear: true));
      } else {
        unawaited(_loadGroups());
      }
    });
  }

  Future<void> _loadGroups() async {
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    final workspaceId = workspace.id;
    final serial = ++_groupsSerial;
    if (mounted) {
      setState(() {
        _groupsLoading = true;
        _groupsError = null;
      });
    }
    try {
      final groups = await ref
          .read(appServicesProvider)
          .host
          .assetGroups(workspaceId);
      if (!mounted || serial != _groupsSerial || workspaceId != _workspaceId) {
        return;
      }
      setState(() {
        _groups = groups;
        _groupsLoading = false;
        _groupsError = null;
      });
    } on Object catch (error) {
      if (!mounted || serial != _groupsSerial || workspaceId != _workspaceId) {
        return;
      }
      setState(() {
        _groupsLoading = false;
        _groupsError = error is HostApiException
            ? error.message
            : tr('资产读取失败，请稍后重试。');
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _serial++;
      setState(() {
        _items = <HostAsset>[];
        _page = null;
        _loading = false;
        _loadingMore = false;
        _exhausted = false;
        _error = null;
      });
      if (_groups == null && !_groupsLoading) {
        unawaited(_loadGroups());
      }
      return;
    }
    setState(() {
      _items = <HostAsset>[];
      _page = null;
      _loading = true;
      _loadingMore = false;
      _exhausted = false;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_loadSearch(clear: true));
    });
  }

  Future<void> _loadSearch({required bool clear}) async {
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    final workspaceId = workspace.id;
    final query = _query.trim();
    if (query.isEmpty) return;
    final serial = ++_serial;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        if (clear) {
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
          .assets(workspaceId, limit: _pageSize, offset: 0, q: query);
      if (!mounted ||
          serial != _serial ||
          workspaceId != _workspaceId ||
          query != _query.trim()) {
        return;
      }
      setState(() {
        _items = List<HostAsset>.of(page.items);
        _page = page;
        _loading = false;
        _loadingMore = false;
        _error = null;
        _exhausted = page.items.isEmpty || page.items.length >= page.totalItems;
      });
    } on Object catch (error) {
      if (!mounted ||
          serial != _serial ||
          workspaceId != _workspaceId ||
          query != _query.trim()) {
        return;
      }
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error is HostApiException
            ? error.message
            : tr('资产读取失败，请稍后重试。');
      });
    }
  }

  Future<void> _loadMore() async {
    final workspace = ref.read(sessionControllerProvider).workspace;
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
    final workspaceId = workspace.id;
    final query = _query.trim();
    final serial = _serial;
    setState(() => _loadingMore = true);
    try {
      final next = await ref
          .read(appServicesProvider)
          .host
          .assets(
            workspaceId,
            limit: _pageSize,
            offset: _items.length,
            q: query,
          );
      if (!mounted ||
          serial != _serial ||
          workspaceId != _workspaceId ||
          query != _query.trim()) {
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
          workspaceId != _workspaceId ||
          query != _query.trim()) {
        return;
      }
      setState(() => _loadingMore = false);
      final message = error is HostApiException
          ? error.message
          : tr('资产读取失败，请稍后重试。');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(assetEventsProvider);
    await _loadGroups();
    if (_query.trim().isNotEmpty) {
      await _loadSearch(clear: true);
    }
  }

  void _toggleSystem(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_expandedSystems.contains(key)) {
        _expandedSystems.remove(key);
      } else {
        _expandedSystems.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('assets')) {
      return ModuleLocked(title: tr('资产与物资'), roles: workspace.gameRoles);
    }
    _syncWorkspace(workspace);

    ref.listen<AsyncValue<List<SyncResourceStatus>>>(syncStatusProvider, (
      previous,
      next,
    ) {
      if (previous != null && next.hasValue && !next.isLoading) {
        _scheduleSyncRefresh();
      }
    });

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
    final searching = _query.trim().isNotEmpty;
    final groups = _groups;

    return SpaceBackdrop(
      child: RefreshIndicator(
        color: AppColors.accent,
        backgroundColor: Colors.white,
        onRefresh: _refresh,
        child: ListView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
          children: [
            Reveal(
              index: 0,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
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
                tr(
                  '军团资产快照，包含物品名称、位置、数量与分栏。名称来自主机缓存的 ESI 名称，估值来自 Fuzzwork Jita 聚合价。',
                ),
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
              child: AppSearchField(
                controller: _searchController,
                hintText: tr('搜索物品名称、位置或 ID'),
                onChanged: _onSearchChanged,
              ),
            ),
            const SizedBox(height: 12),
            if (searching)
              ..._buildSearchResults(hangarNames)
            else
              ..._buildOverview(groups, hangarNames, events),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSearchResults(Map<int, String> hangarNames) {
    final page = _page;
    if (_loading && _items.isEmpty) {
      return const [
        Padding(padding: EdgeInsets.only(top: 4), child: ListSkeleton(rows: 5)),
      ];
    }
    if (_error != null && _items.isEmpty) {
      return [
        GlassPanel(
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: tr('资产读取失败'),
            message: _error,
            action: TextButton(
              onPressed: () => unawaited(_loadSearch(clear: true)),
              child: Text(tr('重试')),
            ),
          ),
        ),
      ];
    }
    if (_items.isEmpty && page != null) {
      return [
        GlassPanel(
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: tr('没有匹配的资产'),
          ),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                trf('显示 {0} / {1} 条', [
                  _items.length,
                  page?.totalItems ?? _items.length,
                ]),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              tr('按类型排序'),
              style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ],
        ),
      ),
      for (final asset in _items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AssetTile(
            asset: asset,
            hangarNames: hangarNames,
            showSystem: true,
          ),
        ),
      if (_loading && _items.isNotEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      const SizedBox(height: 2),
      if (_loadingMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        )
      else if (_hasMore)
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _loadMore,
            icon: const Icon(Icons.expand_more_rounded, size: 19),
            label: Text(tr('加载更多资产')),
          ),
        )
      else if (_items.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            tr('已显示全部资产'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ),
    ];
  }

  List<Widget> _buildOverview(
    HostAssetGroups? groups,
    Map<int, String> hangarNames,
    List<HostAssetEvent> events,
  ) {
    if (groups == null) {
      if (_groupsError != null) {
        return [
          GlassPanel(
            child: EmptyState(
              icon: Icons.error_outline_rounded,
              title: tr('资产读取失败'),
              message: _groupsError,
              action: TextButton(
                onPressed: () => unawaited(_loadGroups()),
                child: Text(tr('重试')),
              ),
            ),
          ),
        ];
      }
      return const [_OverviewSkeleton()];
    }
    if (groups.totalItems == 0) {
      return [
        GlassPanel(
          child: EmptyState(
            icon: Icons.inventory_2_outlined,
            title: tr('还没有同步到军团资产'),
            message: tr('还没有同步到军团资产。授权数据后由主机同步；资产列表会显示物品名称、位置与数量。'),
          ),
        ),
      ];
    }
    final locationCount = groups.distinctLocations;
    return [
      Reveal(index: 3, child: _OverviewCard(groups: groups)),
      const SizedBox(height: 14),
      Reveal(
        index: 4,
        child: SectionTitle(
          tr('按星系查看'),
          subtitle: trf('{0} 个星系 · {1} 个位置', [
            groups.systems.length,
            locationCount,
          ]),
        ),
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < groups.systems.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Reveal(
            index: i > 6 ? 10 : 5 + i,
            child: _SystemCard(
              system: groups.systems[i],
              expanded: _expandedSystems.contains(
                groups.systems[i].systemId ?? 'unknown',
              ),
              onToggle: () =>
                  _toggleSystem(groups.systems[i].systemId ?? 'unknown'),
              onOpenLocation: (location) {
                HapticFeedback.selectionClick();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AssetLocationScreen(
                      location: location,
                      systemName: groups.systems[i].systemName,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      if (events.isNotEmpty) ...[
        const SizedBox(height: 4),
        Reveal(
          index: 12,
          child: GlassPanel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.timeline_rounded,
                      size: 17,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      tr('最近资产变动'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final event in events.take(3)) _AssetEventRow(event),
              ],
            ),
          ),
        ),
      ],
    ];
  }
}

class _OverviewSkeleton extends StatelessWidget {
  const _OverviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.line, width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              SkeletonBox(width: 112, height: 13, radius: 5),
              SizedBox(height: 12),
              SkeletonBox(width: 210, height: 30, radius: 8),
              SizedBox(height: 14),
              SkeletonBox(width: double.infinity, height: 6, radius: 3),
              SizedBox(height: 10),
              SkeletonBox(width: 160, height: 11, radius: 5),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const ListSkeleton(rows: 3, rowHeight: 68),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.groups});

  final HostAssetGroups groups;

  @override
  Widget build(BuildContext context) {
    final total = groups.totalItems;
    final ratio = total <= 0
        ? 0.0
        : (groups.valuedItems / total).clamp(0.0, 1.0);
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('预估资产价值'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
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
          const SizedBox(height: 8),
          AnimatedNumber(
            value: groups.estimatedValue,
            format: (value) => formatIsk(value.toString()),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 12),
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
          const SizedBox(height: 7),
          Text(
            trf('已估值 {0} / {1} 条{2}', [
              groups.valuedItems,
              groups.totalItems,
              groups.unvaluedItems > 0
                  ? trf(' · {0} 条暂无价格', [groups.unvaluedItems])
                  : '',
            ]),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            groups.pricesFetchedAt == null
                ? tr('尚未获取价格数据。')
                : trf('价格更新于 {0}。蓝图拷贝按原物品类型估算，估值仅供参考。', [
                    formatRelative(groups.pricesFetchedAt),
                  ]),
            style: const TextStyle(
              color: AppColors.textFaint,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const Divider(height: 22),
          Row(
            children: [
              Expanded(
                child: _Metric(label: tr('资产条目'), value: total),
              ),
              Container(width: 0.8, height: 30, color: AppColors.hairline),
              Expanded(
                child: _Metric(label: tr('类型'), value: groups.distinctTypes),
              ),
              Container(width: 0.8, height: 30, color: AppColors.hairline),
              Expanded(
                child: _Metric(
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

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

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
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ],
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard({
    required this.system,
    required this.expanded,
    required this.onToggle,
    required this.onOpenLocation,
  });

  final HostAssetGroupSystem system;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<HostAssetGroupLocation> onOpenLocation;

  String get _title {
    final name = system.systemName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    if (system.systemId != null) {
      return trf('星系 #{0}', [system.systemId]);
    }
    return tr('未知星系');
  }

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              child: Row(
                children: [
                  const IconTile(
                    icon: Icons.public_rounded,
                    color: AppColors.accent,
                    size: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.25,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          trf('{0} 个位置 · {1} 条资产', [
                            system.locationCount,
                            system.itemCount,
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatIsk(system.estimatedValue.toString()),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.amber,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 3),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        child: const Icon(
                          Icons.expand_more_rounded,
                          size: 20,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Column(
                      children: [
                        const Divider(height: 1, indent: 14, endIndent: 14),
                        for (var i = 0; i < system.locations.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, indent: 68, endIndent: 14),
                          _LocationRow(
                            location: system.locations[i],
                            onTap: () => onOpenLocation(system.locations[i]),
                          ),
                        ],
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  const _LocationRow({required this.location, required this.onTap});

  final HostAssetGroupLocation location;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final typeId = location.locationTypeId;
    final title = assetLocationDisplayName(
      location.locationId,
      location.locationName,
    );
    final kind = assetLocationKind(location.locationCategory);
    final color = switch (location.locationCategory) {
      'station' => AppColors.accent,
      'structure' => AppColors.success,
      'solar_system' => AppColors.secondary,
      'item' => AppColors.amber,
      _ => AppColors.textMuted,
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
        child: Row(
          children: [
            if (typeId != null && typeId.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: EveTypeIcon(
                  typeId: typeId,
                  size: 36,
                  preferRender: true,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              const SizedBox(width: 9),
            ] else
              const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Pill(
                        label: kind,
                        color: color,
                        icon: switch (location.locationCategory) {
                          'station' => Icons.business_outlined,
                          'structure' => Icons.apartment_outlined,
                          'solar_system' => Icons.public_rounded,
                          'item' => Icons.inventory_2_outlined,
                          _ => Icons.place_outlined,
                        },
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          trf('{0} 条 · 估值 {1}', [
                            location.itemCount,
                            formatIsk(location.estimatedValue.toString()),
                          ]),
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
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: AppColors.textFaint,
            ),
          ],
        ),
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
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
