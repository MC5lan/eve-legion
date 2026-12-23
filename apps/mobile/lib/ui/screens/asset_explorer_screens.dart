import 'dart:async';

import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/eve_catalog.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/asset_tile.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/space_backdrop.dart';
import 'asset_location_screen.dart';
import 'item_detail_screen.dart';

String _systemTitle(HostAssetGroupSystem system) {
  final name = system.systemName?.trim() ?? '';
  if (name.isNotEmpty) return name;
  if (system.systemId != null) return trf('星系 #{0}', [system.systemId]);
  return tr('未知星系');
}

Widget _loadingWindow() => const Padding(
  padding: EdgeInsets.only(top: 6),
  child: ListSkeleton(rows: 4, rowHeight: 68),
);

class _ErrorWindow extends StatelessWidget {
  const _ErrorWindow({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: EmptyState(
        icon: Icons.error_outline_rounded,
        title: tr('资产读取失败'),
        message: message,
        action: TextButton(onPressed: onRetry, child: Text(tr('重试'))),
      ),
    );
  }
}

/// Paginated list of solar systems with held assets.
class AssetSystemsScreen extends ConsumerStatefulWidget {
  const AssetSystemsScreen({super.key});

  @override
  ConsumerState<AssetSystemsScreen> createState() => _AssetSystemsScreenState();
}

class _AssetSystemsScreenState extends ConsumerState<AssetSystemsScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final groupsAsync = ref.watch(assetGroupsProvider);
    final groups = groupsAsync.asData?.value;
    final rows = fixedPageRows(
      context,
      fixedHeight: 58,
      rowExtent: 76,
      min: 3,
      max: 10,
    );
    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                SecondaryHeader(
                  title: tr('按星系浏览'),
                  subtitle: groups == null
                      ? tr('资产')
                      : trf('{0} 个星系 · {1} 个位置', [
                          groups.systems.length,
                          groups.distinctLocations,
                        ]),
                  trailing: IconButton(
                    tooltip: tr('刷新'),
                    onPressed: () => ref.invalidate(assetGroupsProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: groupsAsync.when(
                    loading: () => _loadingWindow(),
                    error: (error, stack) => _ErrorWindow(
                      message: error is HostApiException
                          ? error.message
                          : tr('主机暂时没有响应。'),
                      onRetry: () => ref.invalidate(assetGroupsProvider),
                    ),
                    data: (groups) {
                      if (groups == null || groups.systems.isEmpty) {
                        return GlassPanel(
                          child: EmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: tr('还没有同步到军团资产'),
                          ),
                        );
                      }
                      final systems = groups.systems;
                      final pageCount = (systems.length / rows).ceil();
                      final page = _page.clamp(0, pageCount - 1);
                      final start = page * rows;
                      final slice = systems.sublist(
                        start,
                        (start + rows).clamp(0, systems.length),
                      );
                      return Column(
                        children: [
                          Expanded(
                            child: PagedSwitcher(
                              page: page,
                              child: Column(
                                children: [
                                  for (final system in slice)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: SizedBox(
                                        height: 68,
                                        child: _SystemRow(
                                          system: system,
                                          onTap: () => Navigator.of(context)
                                              .push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      AssetSystemScreen(
                                                        system: system,
                                                      ),
                                                ),
                                              ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          PagerBar(
                            page: page,
                            pageCount: pageCount,
                            onChanged: (value) => setState(() => _page = value),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SystemRow extends StatelessWidget {
  const _SystemRow({required this.system, required this.onTap});

  final HostAssetGroupSystem system;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
        radius: 18,
        child: Row(
          children: [
            const IconTile(
              icon: Icons.public_rounded,
              color: AppColors.accent,
              size: 34,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _systemTitle(system),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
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
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              formatIsk(system.estimatedValue.toString()),
              style: const TextStyle(
                color: AppColors.amber,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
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

/// Paginated list of offices/buildings/space/ship locations in one system.
class AssetSystemScreen extends StatefulWidget {
  const AssetSystemScreen({super.key, required this.system});

  final HostAssetGroupSystem system;

  @override
  State<AssetSystemScreen> createState() => _AssetSystemScreenState();
}

class _AssetSystemScreenState extends State<AssetSystemScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final system = widget.system;
    final rows = fixedPageRows(
      context,
      fixedHeight: 58,
      rowExtent: 72,
      min: 3,
      max: 11,
    );
    final locations = system.locations;
    final pageCount = locations.isEmpty ? 1 : (locations.length / rows).ceil();
    final page = _page.clamp(0, pageCount - 1);
    final start = page * rows;
    final slice = locations.isEmpty
        ? const <HostAssetGroupLocation>[]
        : locations.sublist(start, (start + rows).clamp(0, locations.length));
    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                SecondaryHeader(
                  title: _systemTitle(system),
                  subtitle: trf('{0} 个位置 · {1} 条资产', [
                    system.locationCount,
                    system.itemCount,
                  ]),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: locations.isEmpty
                      ? GlassPanel(
                          child: EmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: tr('该星系没有资产'),
                          ),
                        )
                      : Column(
                          children: [
                            Expanded(
                              child: PagedSwitcher(
                                page: page,
                                child: Column(
                                  children: [
                                    for (final location in slice)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: SizedBox(
                                          height: 64,
                                          child: _LocationRow(
                                            location: location,
                                            onTap: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      AssetLocationScreen(
                                                        location: location,
                                                        systemName:
                                                            system.systemName,
                                                      ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            PagerBar(
                              page: page,
                              pageCount: pageCount,
                              onChanged: (value) =>
                                  setState(() => _page = value),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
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
    return PressableScale(
      onTap: onTap,
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
        radius: 17,
        child: Row(
          children: [
            if (typeId != null && typeId.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: EveTypeIcon(
                  typeId: typeId,
                  size: 36,
                  preferRender: true,
                  borderRadius: BorderRadius.circular(8),
                ),
              )
            else
              const SizedBox(width: 4),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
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
                  const SizedBox(height: 2),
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
                            fontSize: 11.5,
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

/// Paginated full-catalog item search (Chinese and English names, groups and
/// categories are matched by the host through the bundled catalog).
class AssetSearchScreen extends ConsumerStatefulWidget {
  const AssetSearchScreen({super.key});

  @override
  ConsumerState<AssetSearchScreen> createState() => _AssetSearchScreenState();
}

class _AssetSearchScreenState extends ConsumerState<AssetSearchScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  int _page = 0;
  int _pageSize = 6;
  bool _sizeReady = false;
  int _serial = 0;

  List<HostAsset> _items = const <HostAsset>[];
  int _total = 0;
  bool _loading = false;
  String? _error;

  static const _suggestions = <String>['护卫舰', '战列舰', '矿物', '无人机', '弹药', '蓝图'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rows = fixedPageRows(
      context,
      fixedHeight: 128,
      rowExtent: 76,
      min: 3,
      max: 9,
    );
    if (!_sizeReady || rows != _pageSize) {
      _pageSize = rows;
      _sizeReady = true;
      if (_query.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_load(page: 0));
        });
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {
      _query = value;
      _items = const <HostAsset>[];
      _total = 0;
      _error = null;
      _page = 0;
      _loading = value.trim().isNotEmpty;
    });
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _serial++;
      setState(() => _loading = false);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) unawaited(_load(page: 0));
    });
  }

  void _searchSuggestion(String value) {
    _searchController.text = value;
    _searchController.selection = TextSelection.collapsed(offset: value.length);
    _onChanged(value);
  }

  Future<void> _load({required int page}) async {
    final workspace = ref.read(sessionControllerProvider).workspace;
    final query = _query.trim();
    if (workspace == null || query.isEmpty) return;
    final serial = ++_serial;
    setState(() {
      _page = page;
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(appServicesProvider)
          .host
          .assets(
            workspace.id,
            limit: _pageSize,
            offset: page * _pageSize,
            q: query,
          );
      if (!mounted || serial != _serial || query != _query.trim()) {
        return;
      }
      setState(() {
        _items = List<HostAsset>.of(result.items);
        _total = result.totalItems;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || serial != _serial || query != _query.trim()) return;
      setState(() {
        _loading = false;
        _items = const <HostAsset>[];
        _total = 0;
        _error = error is HostApiException
            ? error.message
            : tr('资产读取失败，请稍后重试。');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hangarNames = {
      for (final division
          in ref.watch(divisionsProvider).asData?.value ??
              const <HostDivision>[])
        if (division.kind == 'hangar' && division.name.trim().isNotEmpty)
          division.division: division.name,
    };
    final searching = _query.trim().isNotEmpty;
    final pageCount = _total <= 0 ? 1 : (_total / _pageSize).ceil();
    final page = _page.clamp(0, pageCount - 1);

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                SecondaryHeader(
                  title: tr('搜索物品'),
                  subtitle: tr('支持中文与英文名称、分组和类别'),
                ),
                const SizedBox(height: 8),
                AppSearchField(
                  controller: _searchController,
                  hintText: tr('搜索物品名称、位置或 ID'),
                  onChanged: _onChanged,
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: !searching
                      ? _SearchPrompt(onSuggestion: _searchSuggestion)
                      : _loading
                      ? _loadingWindow()
                      : _error != null
                      ? _ErrorWindow(
                          message: _error!,
                          onRetry: () => unawaited(_load(page: 0)),
                        )
                      : _items.isEmpty
                      ? GlassPanel(
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: tr('没有匹配的资产'),
                          ),
                        )
                      : Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      trf('显示 {0} / {1} 条', [
                                        _items.length,
                                        _total,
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
                                    style: const TextStyle(
                                      color: AppColors.textFaint,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: PagedSwitcher(
                                page: page,
                                child: Column(
                                  children: [
                                    for (final asset in _items)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        child: AssetTile(
                                          asset: asset,
                                          hangarNames: hangarNames,
                                          showSystem: true,
                                          onTap: () => Navigator.of(context)
                                              .push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      ItemDetailScreen(
                                                        typeId:
                                                            int.tryParse(
                                                              asset.typeId,
                                                            ) ??
                                                            0,
                                                        typeName:
                                                            asset.typeName,
                                                        asset: asset,
                                                      ),
                                                ),
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            PagerBar(
                              page: page,
                              pageCount: pageCount,
                              onChanged: (value) =>
                                  unawaited(_load(page: value)),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchPrompt extends StatelessWidget {
  const _SearchPrompt({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 14),
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            children: [
              const IconTile(
                icon: Icons.manage_search_rounded,
                color: AppColors.accent,
                size: 42,
                radius: 14,
              ),
              const SizedBox(height: 10),
              Text(
                tr('搜索物品'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr('输入中文或英文物品名称、分组或类别；例如“护卫舰”“战列舰”或“Rifter”。'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            tr('试试搜索'),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in _AssetSearchScreenState._suggestions)
              GestureDetector(
                onTap: () => onSuggestion(item),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.line, width: 0.8),
                  ),
                  child: Text(
                    tr(item),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Paginated recent asset snapshots changes.
class AssetEventsScreen extends ConsumerStatefulWidget {
  const AssetEventsScreen({super.key});

  @override
  ConsumerState<AssetEventsScreen> createState() => _AssetEventsScreenState();
}

class _AssetEventsScreenState extends ConsumerState<AssetEventsScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(assetEventsProvider);
    final rows = fixedPageRows(
      context,
      fixedHeight: 58,
      rowExtent: 46,
      min: 4,
      max: 12,
    );
    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                SecondaryHeader(
                  title: tr('最近资产变动'),
                  subtitle: tr('资产条目变动由主机同步时对比生成。'),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: eventsAsync.when(
                    loading: () => _loadingWindow(),
                    error: (error, stack) => _ErrorWindow(
                      message: error is HostApiException
                          ? error.message
                          : tr('主机暂时没有响应。'),
                      onRetry: () => ref.invalidate(assetEventsProvider),
                    ),
                    data: (events) {
                      if (events.isEmpty) {
                        return GlassPanel(
                          child: EmptyState(
                            icon: Icons.timeline_rounded,
                            title: tr('还没有资产变动记录'),
                          ),
                        );
                      }
                      final pageCount = (events.length / rows).ceil();
                      final page = _page.clamp(0, pageCount - 1);
                      final start = page * rows;
                      final slice = events.sublist(
                        start,
                        (start + rows).clamp(0, events.length),
                      );
                      return Column(
                        children: [
                          Expanded(
                            child: PagedSwitcher(
                              page: page,
                              child: Column(
                                children: [
                                  for (final event in slice)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: SizedBox(
                                        height: 40,
                                        child: _EventRow(event: event),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          PagerBar(
                            page: page,
                            pageCount: pageCount,
                            onChanged: (value) => setState(() => _page = value),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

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
    final typeId = int.tryParse(event.typeId ?? '');
    final name = typeId != null
        ? EveCatalog.instance.displayName(
            typeId,
            fallback: event.typeName,
            prefix: tr('类型'),
          )
        : (event.typeName ?? tr('未知物品'));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$name ${eventLabel(event.eventType)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
