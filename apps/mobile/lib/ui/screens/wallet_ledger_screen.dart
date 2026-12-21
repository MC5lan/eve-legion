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
import '../../l10n/l10n.dart';

/// Recent corporation wallet journal entries across the seven wallet divisions.
///
/// The host caches up to 30 days of journal entries per division. This screen
/// pages through that snapshot and can filter by division.
class WalletLedgerScreen extends ConsumerStatefulWidget {
  const WalletLedgerScreen({super.key});

  @override
  ConsumerState<WalletLedgerScreen> createState() => _WalletLedgerScreenState();
}

class _WalletLedgerScreenState extends ConsumerState<WalletLedgerScreen> {
  static const _pageSize = 100;

  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';

  String? _loadedWorkspaceId;
  int? _division;
  List<HostWalletJournalEntry> _items = <HostWalletJournalEntry>[];
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _exhausted = false;
  bool _reloadScheduled = false;
  String? _error;
  int _serial = 0;

  bool get _hasMore => !_exhausted && _items.length < _total;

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
    if (!workspace.canView('wallets')) {
      return ModuleLocked(title: tr('钱包流水'), roles: workspace.gameRoles);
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
                              tooltip: tr('返回'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                tr('钱包流水'),
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                            ),
                            IconButton(
                              tooltip: tr('刷新'),
                              visualDensity: VisualDensity.compact,
                              onPressed: _loading
                                  ? null
                                  : () => unawaited(_reload()),
                              icon: const Icon(Icons.refresh_rounded, size: 20),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('最近 30 天的军团钱包流水。金额为 ISK，负数为支出；可按钱包分栏筛选。'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppSearchField(
                          controller: _searchController,
                          hintText: tr('搜索流水、原因、描述或金额'),
                          onChanged: _onSearchChanged,
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              FilterPill(
                                label: tr('全部分栏'),
                                selected: _division == null,
                                onTap: () => _selectDivision(null),
                              ),
                              for (var division = 1; division <= 7; division++)
                                Padding(
                                  padding: const EdgeInsets.only(left: 7),
                                  child: FilterPill(
                                    label:
                                        walletNames[division] ??
                                        trf('分栏 {0}', [division]),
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
                                ? trf('共 {0} 条 · 已加载 {1} 条', [
                                    _total,
                                    _items.length,
                                  ])
                                : trf('共 {0} 条', [_total]),
                            style: const TextStyle(
                              color: AppColors.textFaint,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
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
                            Text(
                              tr('钱包流水读取失败'),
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
                              child: Text(tr('重试')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: EmptyState(
                        icon: _query.trim().isNotEmpty
                            ? Icons.search_off_rounded
                            : Icons.receipt_long_outlined,
                        title: _query.trim().isNotEmpty
                            ? tr('没有匹配的流水')
                            : tr(
                                '还没有同步到钱包流水。拥有 Accountant / Junior Accountant 角色的数据源完成同步后，这里会显示最近 30 天的军团钱包流水。',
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
                        child: _JournalEntryCard(
                          entry: _items[index],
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
                                child: Text(tr('加载更多')),
                              ),
                            )
                          else
                            Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                tr('已显示全部流水'),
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

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      _items = [];
      _total = 0;
      _loading = true;
      _loadingMore = false;
      _exhausted = false;
      _error = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_reload());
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
    final query = _query.trim();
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
          .walletJournal(
            workspace.id,
            division: division,
            limit: _pageSize,
            q: query,
          );
      if (!mounted ||
          serial != _serial ||
          workspace.id != _loadedWorkspaceId ||
          division != _division ||
          query != _query.trim()) {
        return;
      }
      setState(() {
        _items = List<HostWalletJournalEntry>.of(page.items);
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
          division != _division ||
          query != _query.trim()) {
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
    final query = _query.trim();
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
          .walletJournal(
            workspace.id,
            division: division,
            limit: _pageSize,
            offset: _items.length,
            q: query,
          );
      if (!mounted ||
          serial != _serial ||
          workspace.id != _loadedWorkspaceId ||
          query != _query.trim()) {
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
    return tr('钱包流水读取失败，请稍后重试。');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _JournalEntryCard extends StatelessWidget {
  const _JournalEntryCard({required this.entry, this.walletName});

  final HostWalletJournalEntry entry;
  final String? walletName;

  @override
  Widget build(BuildContext context) {
    final amountValue = entry.amount == null
        ? null
        : double.tryParse(entry.amount!);
    final amountColor = amountValue == null || amountValue == 0
        ? AppColors.textMuted
        : amountValue > 0
        ? AppColors.success
        : AppColors.danger;
    final description = entry.description.trim().isEmpty
        ? walletRefTypeLabel(entry.refType)
        : entry.description;
    final reason = entry.reason?.trim();
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    Pill(
                      label: walletRefTypeLabel(entry.refType),
                      color: AppColors.accent,
                    ),
                    Pill(
                      label: walletName ?? trf('分栏 {0}', [entry.division]),
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatDateTime(entry.date),
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    entry.amount == null ? '—' : formatIsk(entry.amount!),
                    style: TextStyle(
                      color: amountColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (entry.balance != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      trf('余额 {0}', [formatIsk(entry.balance!)]),
                      style: const TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (reason != null && reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              trf('原因：{0}', [reason]),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
