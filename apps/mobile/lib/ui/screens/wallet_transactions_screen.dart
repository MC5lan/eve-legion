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

/// Corporation market transactions, filtered by wallet division.
///
/// The host syncs the latest ESI transaction page per division, backfills via
/// `from_id` on first sync, and keeps a rolling 30-day snapshot.
class WalletTransactionsScreen extends ConsumerStatefulWidget {
  const WalletTransactionsScreen({super.key});

  @override
  ConsumerState<WalletTransactionsScreen> createState() =>
      _WalletTransactionsScreenState();
}

class _WalletTransactionsScreenState
    extends ConsumerState<WalletTransactionsScreen> {
  static const _pageSize = 100;

  String? _loadedWorkspaceId;
  int? _division;
  List<HostWalletTransaction> _items = <HostWalletTransaction>[];
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _exhausted = false;
  bool _reloadScheduled = false;
  String? _error;
  int _serial = 0;

  bool get _hasMore => !_exhausted && _items.length < _total;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('wallets')) {
      return ModuleLocked(title: '市场交易', roles: workspace.gameRoles);
    }

    final divisions =
        ref.watch(divisionsProvider).asData?.value ?? const <HostDivision>[];
    final walletNames = {
      for (final division in divisions)
        if (division.kind == 'wallet' && division.name.trim().isNotEmpty)
          division.division: division.name,
    };

    if (_loadedWorkspaceId != workspace.id) {
      _loadedWorkspaceId = workspace.id;
      _division = null;
      _items = [];
      _total = 0;
      _loading = true;
      _loadingMore = false;
      _exhausted = false;
      _error = null;
      _serial++;
      _scheduleReload();
    }

    final showInitialSpinner = _loading && _items.isEmpty && _error == null;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: AppColors.surfaceHigh,
            onRefresh: _reload,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: '返回',
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Text(
                                '市场交易',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '刷新',
                              onPressed: _loading
                                  ? null
                                  : () => unawaited(_reload()),
                              icon: const Icon(Icons.refresh_rounded, size: 20),
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(8, 0, 8, 14),
                          child: Text(
                            '军团钱包里的市场买卖记录，按钱包分栏筛选。首次同步回填最近 30 天，之后增量更新。',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                              height: 1.5,
                            ),
                          ),
                        ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              FilterPill(
                                label: '全部分栏',
                                selected: _division == null,
                                onTap: () => _selectDivision(null),
                              ),
                              for (var division = 1; division <= 7; division++)
                                Padding(
                                  padding: const EdgeInsets.only(left: 7),
                                  child: FilterPill(
                                    label:
                                        walletNames[division] ?? '分栏 $division',
                                    selected: _division == division,
                                    onTap: () => _selectDivision(division),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_total > 0) ...[
                          const SizedBox(height: 12),
                          Text(
                            _items.length < _total
                                ? '共 $_total 笔 · 已加载 ${_items.length} 笔'
                                : '共 $_total 笔',
                            style: const TextStyle(
                              color: AppColors.textFaint,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        const SectionLabel('MARKET TRANSACTIONS'),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                if (showInitialSpinner)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: GlassPanel(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(22),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      ),
                    ),
                  )
                else if (_error != null && _items.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: GlassPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '市场交易读取失败',
                              style: TextStyle(
                                color: AppColors.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _error!,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _loading
                                  ? null
                                  : () => unawaited(_reload()),
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: GlassPanel(
                        child: Text(
                          '还没有同步到市场交易。拥有 Accountant / Junior Accountant 角色的数据源完成同步后，这里会显示最近 30 天的军团市场买卖记录。',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                            height: 1.55,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.builder(
                      itemCount: _items.length,
                      itemBuilder: (context, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _TransactionCard(
                          transaction: _items[index],
                          walletName: walletNames[_items[index].division],
                        ),
                      ),
                    ),
                  ),
                if (_items.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 30),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        children: [
                          if (_loadingMore)
                            const Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(),
                            )
                          else if (_hasMore)
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () => unawaited(_loadMore()),
                                child: const Text('加载更多'),
                              ),
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                '已显示全部交易',
                                style: TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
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

  void _selectDivision(int? division) {
    if (_division == division) return;
    setState(() {
      _division = division;
      _items = [];
      _total = 0;
      _loading = true;
      _loadingMore = false;
      _exhausted = false;
      _error = null;
    });
    unawaited(_reload());
  }

  Future<void> _reload() async {
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null || workspace.id != _loadedWorkspaceId) return;
    final division = _division;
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
          .walletTransactions(
            workspace.id,
            division: division,
            limit: _pageSize,
          );
      if (!mounted ||
          serial != _serial ||
          workspace.id != _loadedWorkspaceId ||
          division != _division) {
        return;
      }
      setState(() {
        _items = List<HostWalletTransaction>.of(page.items);
        _total = page.total;
        _loading = false;
        _loadingMore = false;
        _error = null;
        _exhausted = page.items.isEmpty || page.items.length >= page.total;
      });
    } on Object catch (error) {
      if (!mounted ||
          serial != _serial ||
          workspace.id != _loadedWorkspaceId ||
          division != _division) {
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
    final workspace = ref.read(sessionControllerProvider).workspace;
    final division = _division;
    if (workspace == null ||
        workspace.id != _loadedWorkspaceId ||
        _loading ||
        _loadingMore ||
        _exhausted) {
      return;
    }
    if (_items.length >= _total) {
      setState(() => _exhausted = true);
      return;
    }
    final serial = _serial;
    setState(() => _loadingMore = true);
    try {
      final next = await ref
          .read(appServicesProvider)
          .host
          .walletTransactions(
            workspace.id,
            division: division,
            limit: _pageSize,
            offset: _items.length,
          );
      if (!mounted || serial != _serial || workspace.id != _loadedWorkspaceId) {
        return;
      }
      setState(() {
        _items = [..._items, ...next.items];
        _total = next.total;
        _loadingMore = false;
        _exhausted = next.items.isEmpty || _items.length >= next.total;
      });
    } on Object catch (error) {
      if (!mounted || serial != _serial || workspace.id != _loadedWorkspaceId) {
        return;
      }
      setState(() => _loadingMore = false);
      _showMessage(_describeError(error));
    }
  }

  String _describeError(Object error) {
    if (error is HostApiException) return error.message;
    return '市场交易读取失败，请稍后重试。';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.transaction, this.walletName});

  final HostWalletTransaction transaction;
  final String? walletName;

  @override
  Widget build(BuildContext context) {
    final isBuy = transaction.isBuy;
    final sideColor = isBuy ? AppColors.amber : AppColors.success;
    final typeName = transaction.typeName?.trim().isNotEmpty == true
        ? transaction.typeName!
        : '物品 #${transaction.typeId}';
    final locationName = transaction.locationName?.trim().isNotEmpty == true
        ? transaction.locationName!
        : '地点 #${transaction.locationId}';
    final clientName = transaction.clientName?.trim().isNotEmpty == true
        ? transaction.clientName!
        : '交易对象 #${transaction.clientId}';
    return GlassPanel(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sideColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  isBuy ? Icons.add_shopping_cart_rounded : Icons.sell_outlined,
                  color: sideColor,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      typeName,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${isBuy ? '买入' : '卖出'} · ${walletName ?? '分栏 ${transaction.division}'} · ${transaction.quantity} 件',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        height: 1.35,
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
                    transaction.totalValue == null
                        ? '—'
                        : formatIsk(transaction.totalValue!),
                    style: TextStyle(
                      color: sideColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${formatIsk(transaction.unitPrice)} / 件',
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 12,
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
                    fontSize: 10.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.person_outline_rounded,
                size: 12,
                color: AppColors.textFaint,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  clientName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '交易时间 ${formatDateTime(transaction.date)}',
            style: const TextStyle(color: AppColors.textFaint, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
