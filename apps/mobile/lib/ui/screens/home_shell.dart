import 'dart:ui' show ImageFilter;

import 'package:eve_client/eve_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../state/session_controller.dart';
import '../tabs/assets_tab.dart';
import '../tabs/dashboard_tab.dart';
import '../tabs/finance_tab.dart';
import '../tabs/members_tab.dart';
import '../tabs/more_tab.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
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

    final profile = session.profile;
    var activeCharacterName = tr('EVE 角色');
    if (profile != null) {
      for (final character in profile.characters) {
        if (character.characterId == workspace.activeCharacterId) {
          activeCharacterName = character.name;
          break;
        }
      }
    }
    final activeRoles = workspace.gameRoles.toList()..sort();
    final roleSummary = workspace.isAdmin
        ? tr('工作区管理员')
        : activeRoles.isNotEmpty
        ? activeRoles.take(2).join(' · ')
        : tr('游戏角色授权');

    final destinations = <_TabSpec>[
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
    ];

    void selectTab(int next) {
      if (next == index) return;
      HapticFeedback.selectionClick();
      ref.read(homeTabIndexProvider.notifier).select(next);
    }

    Widget tabRoot(int tabIndex, Widget child) {
      if (!AppLayout.isDesktop(context)) return child;
      return _DesktopTabNavigator(
        key: ValueKey('desktop-tab-$tabIndex'),
        child: child,
      );
    }

    final tabs = FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: slide,
        child: IndexedStack(
          index: index,
          children: [
            tabRoot(
              0,
              DashboardTab(
                onNavigate: (next) =>
                    ref.read(homeTabIndexProvider.notifier).select(next),
              ),
            ),
            tabRoot(1, const MembersTab()),
            tabRoot(2, const AssetsTab()),
            tabRoot(3, const FinanceTab()),
            tabRoot(4, const MoreTab()),
          ],
        ),
      ),
    );

    if (AppLayout.isDesktop(context)) {
      return Scaffold(
        backgroundColor: const Color(0xFFF5F5F7),
        body: Row(
          children: [
            _DesktopSidebar(
              workspace: workspace,
              activeCharacterId: workspace.activeCharacterId,
              activeCharacterName: activeCharacterName,
              roleSummary: roleSummary,
              index: index,
              busy: session.busy,
              destinations: destinations,
              onSelected: selectTab,
              onSwitchWorkspace: () => _showWorkspaceSwitcher(context, ref),
              onRefresh: () => refreshSessionAndWorkspace(context, ref),
            ),
            Expanded(
              child: Column(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: session.busy
                        ? const LinearProgressIndicator(
                            key: ValueKey('desktop-busy'),
                            minHeight: 2,
                          )
                        : const SizedBox(
                            key: ValueKey('desktop-idle'),
                            height: 2,
                          ),
                  ),
                  if (session.error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                      child: SessionErrorBanner(
                        message: session.error!,
                        onDismiss: () => ref
                            .read(sessionControllerProvider.notifier)
                            .clearError(),
                      ),
                    ),
                  Expanded(
                    child: DesktopContentScope(enabled: true, child: tabs),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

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
              Expanded(child: tabs),
            ],
          ),
        ),
        bottomNavigationBar: _IosTabBar(
          index: index,
          onSelected: selectTab,
          destinations: destinations,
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

class _DesktopTabNavigator extends StatelessWidget {
  const _DesktopTabNavigator({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      onGenerateRoute: (settings) => PageRouteBuilder<void>(
        settings: settings,
        pageBuilder: (context, animation, secondaryAnimation) => child,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.workspace,
    required this.activeCharacterId,
    required this.activeCharacterName,
    required this.roleSummary,
    required this.index,
    required this.busy,
    required this.destinations,
    required this.onSelected,
    required this.onSwitchWorkspace,
    required this.onRefresh,
  });

  final WorkspaceAccess workspace;
  final String activeCharacterId;
  final String activeCharacterName;
  final String roleSummary;
  final int index;
  final bool busy;
  final List<_TabSpec> destinations;
  final ValueChanged<int> onSelected;
  final VoidCallback onSwitchWorkspace;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      color: AppColors.ink,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Row(
                children: [
                  const BrandMark(size: 34),
                  const SizedBox(width: 11),
                  const Text(
                    'EVE Legion',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onSwitchWorkspace,
                  borderRadius: BorderRadius.circular(18),
                  hoverColor: Colors.white.withValues(alpha: 0.04),
                  splashColor: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Row(
                      children: [
                        TickerBadge(
                          ticker: workspace.ticker,
                          corporationId: workspace.corporationId,
                          size: 38,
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
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                workspace.isAdmin
                                    ? trf('{0} · 工作区管理员', [workspace.ticker])
                                    : trf('{0} · 游戏角色授权', [workspace.ticker]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF9A9AA0),
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.swap_horiz_rounded,
                          size: 18,
                          color: Color(0xFF9A9AA0),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                tr('军团工作区').toUpperCase(),
                style: const TextStyle(
                  color: Color(0xFF6E6E73),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            for (var i = 0; i < destinations.length; i++)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: _DesktopNavTile(
                  spec: destinations[i],
                  selected: i == index,
                  onTap: () => onSelected(i),
                ),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                height: 0.8,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: EvePortrait(
                      characterId: activeCharacterId,
                      size: 34,
                      borderRadius: BorderRadius.circular(17),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeCharacterName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          roleSummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF9A9AA0),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('刷新角色与权限'),
                    onPressed: busy ? null : onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.white.withValues(
                        alpha: 0.04,
                      ),
                      disabledForegroundColor: const Color(0xFF6E6E73),
                      minimumSize: const Size(34, 34),
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Text(
                'EVE Legion ${AppConfig.appVersion}',
                style: const TextStyle(
                  color: Color(0xFF6E6E73),
                  fontSize: 10.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopNavTile extends StatelessWidget {
  const _DesktopNavTile({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.ink : const Color(0xFFB5B5BA);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        hoverColor: Colors.white.withValues(alpha: 0.06),
        splashColor: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                selected ? spec.selectedIcon : spec.icon,
                size: 19,
                color: foreground,
              ),
              const SizedBox(width: 11),
              Text(
                spec.label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
                  fontFamily: AppFonts.family,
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
