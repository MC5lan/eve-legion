import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';

class CorpDirectoryScreen extends ConsumerWidget {
  const CorpDirectoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
                        '军团资料',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
                  child: Text(
                    '${workspace.ticker} · ${workspace.corporationName}。头衔和分栏名称由主机按权限同步。',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ),
                if (canTitles) ...[
                  const SectionLabel('TITLES'),
                  const SizedBox(height: 7),
                  const Text(
                    '军团头衔定义和它们附带的游戏角色。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  titlesAsync.when(
                    data: (titles) {
                      if (titles.isEmpty) {
                        return const GlassPanel(
                          child: Text(
                            '还没有同步到军团头衔。',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final title in titles)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: _TitleCard(title: title),
                            ),
                        ],
                      );
                    },
                    loading: () => const GlassPanel(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: CircularProgressIndicator(),
                        ),
                      ),
                    ),
                    error: (error, stack) => GlassPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '头衔读取失败',
                            style: TextStyle(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            error is HostApiException
                                ? error.message
                                : '主机暂时没有响应。',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: () => ref.invalidate(titlesProvider),
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                ],
                if (canDivisions) ...[
                  const SectionLabel('DIVISIONS'),
                  const SizedBox(height: 7),
                  const Text(
                    '机库和钱包分栏的显示名称。资产与钱包页面会优先使用这里的名称。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  divisionsAsync.when(
                    data: (divisions) {
                      final hangar = [
                        for (final item in divisions)
                          if (item.kind == 'hangar') item,
                      ];
                      final wallet = [
                        for (final item in divisions)
                          if (item.kind == 'wallet') item,
                      ];
                      if (hangar.isEmpty && wallet.isEmpty) {
                        return const GlassPanel(
                          child: Text(
                            '还没有同步到军团分栏名称。',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          if (hangar.isNotEmpty)
                            _DivisionPanel(title: '机库分栏', items: hangar),
                          if (hangar.isNotEmpty && wallet.isNotEmpty)
                            const SizedBox(height: 10),
                          if (wallet.isNotEmpty)
                            _DivisionPanel(title: '钱包分栏', items: wallet),
                        ],
                      );
                    },
                    loading: () => const GlassPanel(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: CircularProgressIndicator(),
                        ),
                      ),
                    ),
                    error: (error, stack) => GlassPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '分栏读取失败',
                            style: TextStyle(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            error is HostApiException
                                ? error.message
                                : '主机暂时没有响应。',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: () => ref.invalidate(divisionsProvider),
                            child: const Text('重试'),
                          ),
                        ],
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

class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.title});

  final HostCorpTitle title;

  @override
  Widget build(BuildContext context) {
    final name = title.name.isEmpty ? '头衔 #${title.titleId}' : title.name;
    final roles = title.roles.toList()..sort();
    return GlassPanel(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.workspace_premium_outlined,
                  size: 18,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '#${title.titleId}',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
          if (roles.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final role in roles.take(5))
                  Pill(label: role, color: AppColors.secondary),
                if (roles.length > 5)
                  Pill(
                    label: '+${roles.length - 5}',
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 4),
          for (final item in sorted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${item.division}',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.name.trim().isEmpty ? '未命名' : item.name,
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
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(height: 18),
                const GlassPanel(
                  child: Text(
                    '当前角色不能查看军团头衔或分栏资料。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13,
                      height: 1.5,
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
}
