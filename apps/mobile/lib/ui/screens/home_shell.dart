import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import '../tabs/assets_tab.dart';
import '../tabs/dashboard_tab.dart';
import '../tabs/finance_tab.dart';
import '../tabs/members_tab.dart';
import '../tabs/more_tab.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
                child: Row(
                  children: [
                    TickerBadge(ticker: workspace.ticker, size: 42),
                    const SizedBox(width: 11),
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
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            workspace.isAdmin
                                ? '${workspace.ticker} · 工作区管理员'
                                : '${workspace.ticker} · 游戏角色授权',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '切换军团工作区',
                      onPressed: session.busy
                          ? null
                          : () => _showWorkspaceSwitcher(context, ref),
                      icon: const Icon(Icons.swap_horiz_rounded),
                    ),
                    IconButton(
                      tooltip: '刷新角色与权限',
                      onPressed: session.busy
                          ? null
                          : () => refreshSessionAndWorkspace(context, ref),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              if (session.busy) const LinearProgressIndicator(minHeight: 2),
              if (session.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
                  child: SessionErrorBanner(
                    message: session.error!,
                    onDismiss: () => ref
                        .read(sessionControllerProvider.notifier)
                        .clearError(),
                  ),
                ),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: const [
                    DashboardTab(),
                    MembersTab(),
                    AssetsTab(),
                    FinanceTab(),
                    MoreTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (index) => setState(() => _index = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: '指挥舱',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups_rounded),
              label: '人员',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: '物资',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: '财务',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: '我的',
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
      backgroundColor: AppColors.surfaceLow,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 480),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
              children: [
                const SectionLabel('WORKSPACES'),
                const SizedBox(height: 10),
                for (final workspace in profile.workspaces)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: AppColors.surface.withValues(
                        alpha: workspace.id == currentId ? 0.95 : 0.55,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(
                          color: workspace.id == currentId
                              ? AppColors.accent.withValues(alpha: 0.4)
                              : AppColors.line,
                        ),
                      ),
                      child: ListTile(
                        onTap: () => Navigator.pop(sheetContext, workspace.id),
                        leading: Icon(
                          Icons.apartment_rounded,
                          color: workspace.id == currentId
                              ? AppColors.accent
                              : AppColors.textMuted,
                        ),
                        title: Text(
                          workspace.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          workspace.isAdmin ? '管理员' : '成员',
                          style: const TextStyle(fontSize: 11),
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
