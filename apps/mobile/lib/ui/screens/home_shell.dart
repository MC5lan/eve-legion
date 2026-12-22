import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../state/session_controller.dart';
import '../tabs/assets_tab.dart';
import '../tabs/dashboard_tab.dart';
import '../tabs/finance_tab.dart';
import '../tabs/members_tab.dart';
import '../tabs/more_tab.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class HomeTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}

final homeTabIndexProvider = NotifierProvider<HomeTabNotifier, int>(
  HomeTabNotifier.new,
);

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _tabController;
  int? _lastIndex;

  @override
  void initState() {
    super.initState();
    _tabController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    final index = ref.watch(homeTabIndexProvider);
    if (_lastIndex != null && _lastIndex != index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tabController.forward(from: 0);
      });
    }
    _lastIndex = index;

    final fade = CurvedAnimation(parent: _tabController, curve: Curves.easeOut);
    final slide = Tween<Offset>(begin: const Offset(0, 0.018), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _tabController, curve: Curves.easeOutCubic),
        );

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.white,
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
                child: Row(
                  children: [
                    TickerBadge(
                      ticker: workspace.ticker,
                      corporationId: workspace.corporationId,
                      size: 40,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            workspace.corporationName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            workspace.isAdmin
                                ? trf('{0} · 工作区管理员', [workspace.ticker])
                                : trf('{0} · 游戏角色授权', [workspace.ticker]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: tr('切换军团工作区'),
                      onPressed: session.busy
                          ? null
                          : () => _showWorkspaceSwitcher(context, ref),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: tr('刷新角色与权限'),
                      onPressed: session.busy
                          ? null
                          : () => refreshSessionAndWorkspace(context, ref),
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: session.busy
                    ? const Padding(
                        key: ValueKey('busy'),
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: ClipRRect(
                          borderRadius: BorderRadius.all(Radius.circular(4)),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      )
                    : const SizedBox(key: ValueKey('idle'), height: 2),
              ),
              if (session.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                  child: SessionErrorBanner(
                    message: session.error!,
                    onDismiss: () => ref
                        .read(sessionControllerProvider.notifier)
                        .clearError(),
                  ),
                ),
              Expanded(
                child: FadeTransition(
                  opacity: fade,
                  child: SlideTransition(
                    position: slide,
                    child: IndexedStack(
                      index: index,
                      children: [
                        DashboardTab(
                          onNavigate: (next) => ref
                              .read(homeTabIndexProvider.notifier)
                              .select(next),
                        ),
                        const MembersTab(),
                        const AssetsTab(),
                        const FinanceTab(),
                        const MoreTab(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _IosTabBar(
          index: index,
          onSelected: (next) {
            if (next == index) return;
            HapticFeedback.selectionClick();
            ref.read(homeTabIndexProvider.notifier).select(next);
          },
          destinations: [
            _TabSpec(
              icon: Icons.grid_view_outlined,
              selectedIcon: Icons.grid_view_rounded,
              label: tr('指挥舱'),
            ),
            _TabSpec(
              icon: Icons.groups_outlined,
              selectedIcon: Icons.groups_rounded,
              label: tr('人员'),
            ),
            _TabSpec(
              icon: Icons.inventory_2_outlined,
              selectedIcon: Icons.inventory_2_rounded,
              label: tr('物资'),
            ),
            _TabSpec(
              icon: Icons.account_balance_wallet_outlined,
              selectedIcon: Icons.account_balance_wallet_rounded,
              label: tr('财务'),
            ),
            _TabSpec(
              icon: Icons.person_outline_rounded,
              selectedIcon: Icons.person_rounded,
              label: tr('我的'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showWorkspaceSwitcher(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final session = ref.read(sessionControllerProvider);
    final profile = session.profile;
    if (profile == null) return;
    final currentId = session.workspace?.id;
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 480),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: SectionLabel(tr('军团工作区')),
                ),
                for (final workspace in profile.workspaces)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: workspace.id == currentId
                          ? AppColors.surfaceHigh
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: AppColors.line),
                      ),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        onTap: () => Navigator.pop(sheetContext, workspace.id),
                        leading: Icon(
                          Icons.apartment_rounded,
                          color: workspace.id == currentId
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                        title: Text(
                          workspace.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        subtitle: Text(
                          workspace.isAdmin ? tr('管理员') : tr('成员'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        trailing: workspace.id == currentId
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.accent,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!context.mounted || selected == null || selected == currentId) return;
    final ok = await ref
        .read(sessionControllerProvider.notifier)
        .selectWorkspace(selected);
    if (ok) {
      invalidateWorkspaceData(ref);
    } else if (context.mounted) {
      final error = ref.read(sessionControllerProvider).error;
      if (error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error)));
      }
    }
  }
}

class _TabSpec {
  const _TabSpec({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _IosTabBar extends StatelessWidget {
  const _IosTabBar({
    required this.index,
    required this.onSelected,
    required this.destinations,
  });

  final int index;
  final ValueChanged<int> onSelected;
  final List<_TabSpec> destinations;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 26,
              offset: Offset(0, 8),
            ),
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              height: 62,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: AppColors.line, width: 0.8),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    Expanded(
                      child: _TabButton(
                        spec: destinations[i],
                        selected: i == index,
                        onTap: () => onSelected(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceHigh : Colors.transparent,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: Icon(
                  selected ? spec.selectedIcon : spec.icon,
                  size: 22,
                  color: selected ? AppColors.text : const Color(0xFF8E8E93),
                ),
              ),
              const SizedBox(height: 1.5),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? AppColors.text : const Color(0xFF8E8E93),
                ),
                child: Text(spec.label, maxLines: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
