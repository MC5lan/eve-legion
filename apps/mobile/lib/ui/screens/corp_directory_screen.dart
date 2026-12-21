import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';

class CorpDirectoryScreen extends ConsumerStatefulWidget {
  const CorpDirectoryScreen({super.key});

  @override
  ConsumerState<CorpDirectoryScreen> createState() =>
      _CorpDirectoryScreenState();
}

class _CorpDirectoryScreenState extends ConsumerState<CorpDirectoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();
    final canTitles = workspace.canView('titles');
    final canDivisions = workspace.canView('divisions');
    if (!canTitles && !canDivisions) {
      return const _DirectoryLockedScreen();
    }

    final titlesAsync = ref.watch(titlesProvider);
    final divisionsAsync = ref.watch(divisionsProvider);
    final query = _query.trim().toLowerCase();

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: AppColors.surfaceHigh,
            onRefresh: () async {
              ref.invalidate(titlesProvider);
              ref.invalidate(divisionsProvider);
              try {
                await ref.read(titlesProvider.future);
              } on Object {
                // The section renders its own error state.
              }
              try {
                await ref.read(divisionsProvider.future);
              } on Object {
                // The section renders its own error state.
              }
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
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
                        tr('军团资料'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  trf('{0} · {1}。头衔和分栏名称由主机按权限同步。', [
                    workspace.ticker,
                    workspace.corporationName,
                  ]),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                AppSearchField(
                  controller: _searchController,
                  hintText: tr('搜索头衔、分栏或角色'),
                  onChanged: (value) => setState(() => _query = value),
                ),
                const SizedBox(height: 14),
                if (canTitles) ...[
                  SectionTitle(tr('军团头衔'), subtitle: tr('军团头衔定义和它们附带的游戏角色。')),
                  const SizedBox(height: 8),
                  titlesAsync.when(
                    data: (titles) {
                      if (titles.isEmpty) {
                        return EmptyState(
                          icon: Icons.workspace_premium_outlined,
                          title: tr('还没有同步到军团头衔。'),
                        );
                      }
                      final filtered = [
                        for (final title in titles)
                          if (_matchesTitle(title, query)) title,
                      ];
                      if (filtered.isEmpty) {
                        return EmptyState(
                          icon: Icons.search_off_rounded,
                          title: tr('没有匹配的资料'),
                        );
                      }
                      return Column(
                        children: [
                          for (final title in filtered)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _TitleCard(title: title),
                            ),
                        ],
                      );
                    },
                    loading: () => const Padding(
                      padding: EdgeInsets.all(18),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, stack) => EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: tr('头衔读取失败'),
                      message: error is HostApiException
                          ? error.message
                          : tr('主机暂时没有响应。'),
                      action: TextButton(
                        onPressed: () => ref.invalidate(titlesProvider),
                        child: Text(tr('重试')),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (canDivisions) ...[
                  SectionTitle(
                    tr('分栏名称'),
                    subtitle: tr('机库和钱包分栏的显示名称。资产与钱包页面会优先使用这里的名称。'),
                  ),
                  const SizedBox(height: 8),
                  divisionsAsync.when(
                    data: (divisions) {
                      final hangar = [
                        for (final item in divisions)
                          if (item.kind == 'hangar' &&
                              _matchesDivision(item, query))
                            item,
                      ];
                      final wallet = [
                        for (final item in divisions)
                          if (item.kind == 'wallet' &&
                              _matchesDivision(item, query))
                            item,
                      ];
                      if (hangar.isEmpty && wallet.isEmpty) {
                        return EmptyState(
                          icon: query.isEmpty
                              ? Icons.view_list_outlined
                              : Icons.search_off_rounded,
                          title: query.isEmpty
                              ? tr('还没有同步到军团分栏名称。')
                              : tr('没有匹配的资料'),
                        );
                      }
                      return Column(
                        children: [
                          if (hangar.isNotEmpty)
                            _DivisionPanel(title: tr('机库分栏'), items: hangar),
                          if (hangar.isNotEmpty && wallet.isNotEmpty)
                            const SizedBox(height: 8),
                          if (wallet.isNotEmpty)
                            _DivisionPanel(title: tr('钱包分栏'), items: wallet),
                        ],
                      );
                    },
                    loading: () => const Padding(
                      padding: EdgeInsets.all(18),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, stack) => EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: tr('分栏读取失败'),
                      message: error is HostApiException
                          ? error.message
                          : tr('主机暂时没有响应。'),
                      action: TextButton(
                        onPressed: () => ref.invalidate(divisionsProvider),
                        child: Text(tr('重试')),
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

  bool _matchesTitle(HostCorpTitle title, String query) {
    if (query.isEmpty) return true;
    final fields = [title.name, title.titleId, ...title.roles];
    return fields.any((field) => field.toLowerCase().contains(query));
  }

  bool _matchesDivision(HostDivision division, String query) {
    if (query.isEmpty) return true;
    final fields = [division.name, '${division.division}', division.kind];
    return fields.any((field) => field.toLowerCase().contains(query));
  }
}

class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.title});

  final HostCorpTitle title;

  @override
  Widget build(BuildContext context) {
    final name = title.name.isEmpty
        ? trf('头衔 #{0}', [title.titleId])
        : title.name;
    final roles = title.roles.toList()..sort();
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_outlined,
                size: 17,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '#${title.titleId}',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          if (roles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final role in roles.take(6))
                  Pill(label: role, color: AppColors.secondary),
                if (roles.length > 6)
                  Pill(
                    label: '+${roles.length - 6}',
                    color: AppColors.textFaint,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DivisionPanel extends StatelessWidget {
  const _DivisionPanel({required this.title, required this.items});

  final String title;
  final List<HostDivision> items;

  @override
  Widget build(BuildContext context) {
    final sorted = [...items]..sort((a, b) => a.division.compareTo(b.division));
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          for (final item in sorted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceHigh,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${item.division}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.name.trim().isEmpty ? tr('未命名') : item.name,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DirectoryLockedScreen extends StatelessWidget {
  const _DirectoryLockedScreen();

  @override
  Widget build(BuildContext context) {
    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(height: 14),
                EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: tr('当前角色不能查看军团头衔或分栏资料。'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
