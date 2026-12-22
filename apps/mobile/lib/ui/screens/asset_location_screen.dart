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

/// Paginated assets held at one EVE location (structure, office, system or
/// container). The location header uses the real structure/station image.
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
  static const _pageSize = 100;

  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';

  List<HostAsset> _items = <HostAsset>[];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _exhausted = false;
  String? _error;
  int _serial = 0;

  bool get _hasMore => !_exhausted && _items.length < _total;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load(clear: true));
    });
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
      _items = <HostAsset>[];
      _total = 0;
      _loading = true;
      _loadingMore = false;
      _exhausted = false;
      _error = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_load(clear: true));
    });
  }

  Future<void> _load({required bool clear}) async {
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    final serial = ++_serial;
    final query = _query.trim();
    if (mounted) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        if (clear) {
          _items = <HostAsset>[];
          _total = 0;
          _exhausted = false;
        }
      });
    }
    try {
      final page = await ref
          .read(appServicesProvider)
          .host
          .assets(
            workspace.id,
            limit: _pageSize,
            offset: 0,
            q: query,
            locationId: widget.location.locationId,
          );
      if (!mounted || serial != _serial || query != _query.trim()) return;
      setState(() {
        _items = List<HostAsset>.of(page.items);
        _total = page.totalItems;
        _loading = false;
        _loadingMore = false;
        _error = null;
        _exhausted = page.items.isEmpty || page.items.length >= page.totalItems;
      });
    } on Object catch (error) {
      if (!mounted || serial != _serial || query != _query.trim()) return;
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
    if (workspace == null ||
        _loading ||
        _loadingMore ||
        _exhausted ||
        _items.length >= _total) {
      return;
    }
    final serial = _serial;
    final query = _query.trim();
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
            locationId: widget.location.locationId,
          );
      if (!mounted || serial != _serial || query != _query.trim()) return;
      setState(() {
        _items = [..._items, ...next.items];
        _total = next.totalItems;
        _loadingMore = false;
        _exhausted = next.items.isEmpty || _items.length >= next.totalItems;
      });
    } on Object catch (error) {
      if (!mounted || serial != _serial || query != _query.trim()) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is HostApiException ? error.message : tr('资产读取失败，请稍后重试。'),
          ),
        ),
      );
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
      fallbackSystem: widget.systemName,
    );
    final kind = assetLocationKind(location.locationCategory);
    final system = widget.systemName?.trim();
    final typeId = location.locationTypeId;
    final searching = _query.trim().isNotEmpty;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: Colors.white,
            onRefresh: () => _load(clear: true),
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: tr('返回'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (typeId != null && typeId.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.hairline),
                        ),
                        child: EveTypeIcon(
                          typeId: typeId,
                          size: 40,
                          preferRender: true,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.35,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$kind${system != null && system.isNotEmpty ? ' · $system' : ''} · ${trf('{0} 条资产', [location.itemCount])}',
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
                  ],
                ),
                const SizedBox(height: 12),
                Reveal(
                  index: 1,
                  child: GlassPanel(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('资产条目'),
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 3),
                              AnimatedNumber(
                                value: location.itemCount.toDouble(),
                                format: (value) => '${value.round()}',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 0.8,
                          height: 34,
                          color: AppColors.hairline,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('预估资产价值'),
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 3),
                              AnimatedNumber(
                                value: location.estimatedValue,
                                format: (value) => formatIsk(value.toString()),
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.amber,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AppSearchField(
                  controller: _searchController,
                  hintText: tr('搜索该位置的物品或 ID'),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 10),
                if (!_loading &&
                    _error == null &&
                    (_items.isNotEmpty || _total > 0)) ...[
                  Text(
                    searching
                        ? trf('显示 {0} / {1} 条', [_items.length, _total])
                        : trf('共 {0} 条', [_total]),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (_loading && _items.isEmpty)
                  const ListSkeleton(rows: 5)
                else if (_error != null && _items.isEmpty)
                  GlassPanel(
                    child: EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: tr('资产读取失败'),
                      message: _error,
                      action: TextButton(
                        onPressed: () => unawaited(_load(clear: true)),
                        child: Text(tr('重试')),
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  GlassPanel(
                    child: EmptyState(
                      icon: searching
                          ? Icons.search_off_rounded
                          : Icons.inventory_2_outlined,
                      title: searching ? tr('没有匹配的资产') : tr('还没有同步到军团资产'),
                    ),
                  )
                else
                  Column(
                    children: [
                      for (final asset in _items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AssetTile(
                            asset: asset,
                            hangarNames: hangarNames,
                            showSystem: false,
                          ),
                        ),
                    ],
                  ),
                if (_items.isNotEmpty) ...[
                  const SizedBox(height: 4),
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
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        tr('已显示全部资产'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
