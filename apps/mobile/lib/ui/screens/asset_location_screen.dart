import 'dart:async';

import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
import 'item_detail_screen.dart';

/// Paginated assets held at one EVE location (structure, office, system or
/// ship/container). Shows the real location image and bundled item thumbnails.
class AssetLocationScreen extends ConsumerStatefulWidget {
  const AssetLocationScreen({
    super.key,
    required this.location,
    this.systemName,
  });

  final HostAssetGroupLocation location;
  final String? systemName;

  @override
  ConsumerState<AssetLocationScreen> createState() =>
      _AssetLocationScreenState();
}

class _AssetLocationScreenState extends ConsumerState<AssetLocationScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  int _page = 0;
  int _pageSize = 6;
  bool _sizeReady = false;
  int _serial = 0;

  List<HostAsset> _items = const <HostAsset>[];
  int _total = 0;
  bool _loading = true;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rows = fixedPageRows(
      context,
      fixedHeight: 150,
      rowExtent: 76,
      min: 2,
      max: 9,
    );
    if (!_sizeReady || rows != _pageSize) {
      _pageSize = rows;
      _sizeReady = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load(page: 0));
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      _page = 0;
      _items = const <HostAsset>[];
      _total = 0;
      _loading = true;
      _error = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) unawaited(_load(page: 0));
    });
  }

  Future<void> _load({required int page}) async {
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    final serial = ++_serial;
    final query = _query.trim();
    if (mounted) {
      setState(() {
        _page = page;
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await ref
          .read(appServicesProvider)
          .host
          .assets(
            workspace.id,
            limit: _pageSize,
            offset: page * _pageSize,
            q: query,
            locationId: widget.location.locationId,
          );
      if (!mounted || serial != _serial || query != _query.trim()) return;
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
    final location = widget.location;
    final hangarNames = {
      for (final division
          in ref.watch(divisionsProvider).asData?.value ??
              const <HostDivision>[])
        if (division.kind == 'hangar' && division.name.trim().isNotEmpty)
          division.division: division.name,
    };
    final title = assetLocationDisplayName(
      location.locationId,
      location.locationName,
    );
    final kind = assetLocationKind(location.locationCategory);
    final system = widget.systemName?.trim();
    final typeId = location.locationTypeId;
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
                  title: title,
                  subtitle:
                      '$kind${system != null && system.isNotEmpty ? ' · $system' : ''} · ${trf('{0} 条资产', [location.itemCount])}',
                  leading: typeId != null && typeId.isNotEmpty
                      ? Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.hairline),
                          ),
                          child: EveTypeIcon(
                            typeId: typeId,
                            size: 36,
                            preferRender: true,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        )
                      : null,
                  trailing: IconButton(
                    tooltip: tr('刷新'),
                    onPressed: () => unawaited(_load(page: page)),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 8),
                AppSearchField(
                  controller: _searchController,
                  hintText: tr('搜索该位置的物品或 ID'),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: _loading && _items.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: ListSkeleton(rows: 4, rowHeight: 68),
                        )
                      : _error != null
                      ? GlassPanel(
                          child: EmptyState(
                            icon: Icons.error_outline_rounded,
                            title: tr('资产读取失败'),
                            message: _error,
                            action: TextButton(
                              onPressed: () => unawaited(_load(page: page)),
                              child: Text(tr('重试')),
                            ),
                          ),
                        )
                      : _items.isEmpty
                      ? GlassPanel(
                          child: EmptyState(
                            icon: searching
                                ? Icons.search_off_rounded
                                : Icons.inventory_2_outlined,
                            title: searching ? tr('没有匹配的资产') : tr('该位置没有资产'),
                          ),
                        )
                      : Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      searching
                                          ? trf('显示 {0} / {1} 条', [
                                              _items.length,
                                              _total,
                                            ])
                                          : trf('共 {0} 条', [_total]),
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    trf('位置资产 · 估值 {0}', [
                                      formatIsk(
                                        location.estimatedValue.toString(),
                                      ),
                                    ]),
                                    style: const TextStyle(
                                      color: AppColors.textFaint,
                                      fontSize: 11.5,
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
                                          showSystem: false,
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    ItemDetailScreen(
                                                      typeId:
                                                          int.tryParse(
                                                            asset.typeId,
                                                          ) ??
                                                          0,
                                                      typeName: asset.typeName,
                                                      asset: asset,
                                                      locationName: title,
                                                    ),
                                              ),
                                            );
                                          },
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
