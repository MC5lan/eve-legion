import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../desktop/desktop_pages.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';

/// Members overview visible on one screen; the full searchable list and event
/// history live in paginated secondary windows.
class MembersTab extends ConsumerWidget {
  const MembersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('members')) {
      return ModuleLocked(title: tr('成员'), roles: workspace.gameRoles);
    }
    if (AppLayout.isDesktop(context)) {
      return DesktopMembersTab(
        onOpenMembers: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MembersListScreen()),
        ),
        onOpenEvents: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MemberEventsScreen()),
        ),
      );
    }

    final membersAsync = ref.watch(membersProvider);
    final members = membersAsync.asData?.value ?? const <HostMember>[];
    final events =
        ref.watch(memberEventsProvider).asData?.value ??
        const <HostMemberEvent>[];
    final memberRoles =
        ref.watch(memberRolesProvider).asData?.value ??
        const <HostMemberRole>[];

    final activeCount = members.where((member) => member.isActive).length;
    final leftCount = members.length - activeCount;

    final roleCounts = <String, int>{};
    for (final row in memberRoles) {
      for (final role in row.roles) {
        roleCounts[role] = (roleCounts[role] ?? 0) + 1;
      }
    }
    final topRoles = roleCounts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });

    return SpaceBackdrop(
      child: FixedTabBody(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Reveal(
              index: 0,
              child: Text(
                tr('军团成员'),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
            ),
            const SizedBox(height: 1),
            Reveal(
              index: 1,
              child: Text(
                tr('成员加入与离开由主机定时对比完整名单生成。'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 10),
            membersAsync.when(
              loading: () => const Column(
                children: [
                  SkeletonBox(height: 76, radius: 20),
                  SizedBox(height: 10),
                  SkeletonBox(height: 62, radius: 18),
                  SizedBox(height: 10),
                  SkeletonBox(height: 104, radius: 20),
                ],
              ),
              error: (error, stack) => GlassPanel(
                child: EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: tr('成员数据读取失败'),
                  message: error is HostApiException
                      ? error.message
                      : tr('主机暂时没有响应。'),
                  action: TextButton(
                    onPressed: () => ref.invalidate(membersProvider),
                    child: Text(tr('重试')),
                  ),
                ),
              ),
              data: (loaded) {
                if (loaded.isEmpty) {
                  return GlassPanel(
                    child: EmptyState(
                      icon: Icons.groups_outlined,
                      title: tr('还没有同步成员'),
                      message: tr('返回指挥舱授权军团数据并执行一次同步，成员名单会出现在这里。'),
                    ),
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Reveal(
                      index: 2,
                      child: GlassPanel(
                        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                        radius: 20,
                        child: Row(
                          children: [
                            Expanded(
                              child: _MemberMetric(
                                label: tr('全部'),
                                value: members.length,
                                color: AppColors.ink,
                              ),
                            ),
                            Container(
                              width: 0.8,
                              height: 30,
                              color: AppColors.hairline,
                            ),
                            Expanded(
                              child: _MemberMetric(
                                label: tr('活跃'),
                                value: activeCount,
                                color: AppColors.success,
                              ),
                            ),
                            Container(
                              width: 0.8,
                              height: 30,
                              color: AppColors.hairline,
                            ),
                            Expanded(
                              child: _MemberMetric(
                                label: tr('离开'),
                                value: leftCount,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 3,
                      child: GlassPanel(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        radius: 18,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.badge_outlined,
                                  size: 15,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tr('角色分布'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  trf('{0} 位活跃', [activeCount]),
                                  style: const TextStyle(
                                    color: AppColors.textFaint,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            if (topRoles.isEmpty)
                              Text(
                                tr('暂无同步的角色数据'),
                                style: const TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 12,
                                ),
                              )
                            else
                              Wrap(
                                spacing: 5,
                                runSpacing: 5,
                                children: [
                                  for (final entry in topRoles.take(5))
                                    Pill(
                                      label: '${entry.key} ${entry.value}',
                                      color: entry.key == 'Director'
                                          ? AppColors.amber
                                          : AppColors.secondary,
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 4,
                      child: GlassPanel(
                        padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
                        radius: 18,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.timeline_rounded,
                                  size: 15,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tr('最近变动'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                if (events.length > 3)
                                  InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const MemberEventsScreen(),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        tr('全部'),
                                        style: const TextStyle(
                                          color: AppColors.accent,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (events.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                  tr('最近没有成员加入或离开。'),
                                  style: const TextStyle(
                                    color: AppColors.textFaint,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            else
                              for (final event in events.take(3))
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: _EventRow(event: event),
                                ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 5,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const MembersListScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.groups_rounded, size: 18),
                        label: Text(
                          tr('成员名单'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberMetric extends StatelessWidget {
  const _MemberMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedNumber(
          value: value.toDouble(),
          format: (animated) => '${animated.round()}',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final HostMemberEvent event;

  @override
  Widget build(BuildContext context) {
    final joined = event.eventType == 'joined';
    return Row(
      children: [
        Icon(
          joined
              ? Icons.person_add_alt_1_outlined
              : Icons.person_remove_alt_1_outlined,
          size: 15,
          color: joined ? AppColors.success : AppColors.textMuted,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            '${event.name ?? trf('角色 {0}', [event.characterId])} ${eventLabel(event.eventType)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          formatRelative(event.detectedAt),
          style: const TextStyle(color: AppColors.textFaint, fontSize: 11),
        ),
      ],
    );
  }
}

/// Full searchable, filterable member list split into pages so the window
/// never needs vertical scrolling.
class MembersListScreen extends ConsumerStatefulWidget {
  const MembersListScreen({super.key});

  @override
  ConsumerState<MembersListScreen> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends ConsumerState<MembersListScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  int _filter = 0;
  int _page = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(membersProvider);
    final memberRoles =
        ref.watch(memberRolesProvider).asData?.value ??
        const <HostMemberRole>[];
    final rolesByCharacter = {
      for (final role in memberRoles) role.characterId: role.roles,
    };
    final memberTitles =
        ref.watch(memberTitlesProvider).asData?.value ??
        const <HostMemberTitle>[];
    final corpTitles =
        ref.watch(titlesProvider).asData?.value ?? const <HostCorpTitle>[];
    final titleNames = {
      for (final title in corpTitles)
        title.titleId: title.name.isEmpty
            ? trf('头衔 #{0}', [title.titleId])
            : title.name,
    };
    final titlesByCharacter = {
      for (final assignment in memberTitles)
        assignment.characterId: {
          for (final id in assignment.titleIds)
            titleNames[id] ?? trf('头衔 #{0}', [id]),
        },
    };

    final rows = fixedPageRows(
      context,
      fixedHeight: 182,
      rowExtent: 50,
      min: 4,
      max: 11,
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
                  title: tr('成员名单'),
                  subtitle: membersAsync.asData == null
                      ? tr('军团成员')
                      : trf('全部角色 · {0}', [membersAsync.asData!.value.length]),
                ),
                const SizedBox(height: 8),
                AppSearchField(
                  controller: _searchController,
                  hintText: tr('搜索成员、角色、头衔或 ID'),
                  onChanged: (value) => setState(() {
                    _query = value;
                    _page = 0;
                  }),
                ),
                const SizedBox(height: 8),
                AppSegmented<int>(
                  height: 36,
                  fontSize: 13,
                  selected: _filter,
                  onChanged: (value) => setState(() {
                    _filter = value;
                    _page = 0;
                  }),
                  segments: [
                    AppSegment(value: 0, label: tr('全部')),
                    AppSegment(value: 1, label: tr('活跃')),
                    AppSegment(value: 2, label: tr('离开')),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: membersAsync.when(
                    loading: () => const ListSkeleton(rows: 6, rowHeight: 44),
                    error: (error, stack) => GlassPanel(
                      child: EmptyState(
                        icon: Icons.error_outline_rounded,
                        title: tr('成员数据读取失败'),
                        message: error is HostApiException
                            ? error.message
                            : tr('主机暂时没有响应。'),
                        action: TextButton(
                          onPressed: () => ref.invalidate(membersProvider),
                          child: Text(tr('重试')),
                        ),
                      ),
                    ),
                    data: (members) {
                      if (members.isEmpty) {
                        return GlassPanel(
                          child: EmptyState(
                            icon: Icons.groups_outlined,
                            title: tr('还没有同步成员'),
                          ),
                        );
                      }
                      final filtered = _filtered(
                        members,
                        rolesByCharacter,
                        titlesByCharacter,
                      );
                      if (filtered.isEmpty) {
                        return GlassPanel(
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: tr('没有匹配的成员'),
                          ),
                        );
                      }
                      final pageCount = (filtered.length / rows).ceil();
                      final page = _page.clamp(0, pageCount - 1);
                      final start = page * rows;
                      final slice = filtered.sublist(
                        start,
                        (start + rows).clamp(0, filtered.length),
                      );
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 0, 2, 5),
                            child: Row(
                              children: [
                                Text(
                                  _query.trim().isEmpty && _filter == 0
                                      ? trf('全部角色 · {0}', [members.length])
                                      : trf('显示 {0} / {1} 条', [
                                          filtered.length,
                                          members.length,
                                        ]),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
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
                                  for (final member in slice)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: SizedBox(
                                        height: 44,
                                        child: _MemberRow(
                                          member: member,
                                          roles:
                                              rolesByCharacter[member
                                                  .characterId] ??
                                              const {},
                                          titles:
                                              titlesByCharacter[member
                                                  .characterId] ??
                                              const {},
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

  List<HostMember> _filtered(
    List<HostMember> members,
    Map<String, Set<String>> rolesByCharacter,
    Map<String, Set<String>> titlesByCharacter,
  ) {
    final query = _query.trim().toLowerCase();
    return [
      for (final member in members)
        if ((_filter == 0 ||
                (_filter == 1 && member.isActive) ||
                (_filter == 2 && !member.isActive)) &&
            _matches(member, query, rolesByCharacter, titlesByCharacter))
          member,
    ];
  }

  bool _matches(
    HostMember member,
    String query,
    Map<String, Set<String>> rolesByCharacter,
    Map<String, Set<String>> titlesByCharacter,
  ) {
    if (query.isEmpty) return true;
    final fields = <String>[
      member.name ?? '',
      member.characterId,
      ...?rolesByCharacter[member.characterId],
      ...?titlesByCharacter[member.characterId],
    ];
    return fields.any((field) => field.toLowerCase().contains(query));
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.roles,
    required this.titles,
  });

  final HostMember member;
  final Set<String> roles;
  final Set<String> titles;

  @override
  Widget build(BuildContext context) {
    final name = member.name ?? trf('角色 {0}', [member.characterId]);
    final details = [
      ...roles.toList()..sort(),
      ...titles.toList()..sort(),
    ].join(' · ');
    final presenceColor = member.isActive
        ? AppColors.success
        : AppColors.textFaint;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line, width: 0.8),
            ),
            child: EvePortrait(
              characterId: member.characterId,
              size: 34,
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          color: member.isActive
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: presenceColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      member.isActive ? tr('活跃') : tr('离开'),
                      style: TextStyle(
                        color: presenceColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (details.isNotEmpty)
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            formatRelative(member.lastSeenAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

/// Paginated member join/leave events window.
class MemberEventsScreen extends ConsumerStatefulWidget {
  const MemberEventsScreen({super.key});

  @override
  ConsumerState<MemberEventsScreen> createState() => _MemberEventsScreenState();
}

class _MemberEventsScreenState extends ConsumerState<MemberEventsScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(memberEventsProvider);
    final rows = fixedPageRows(
      context,
      fixedHeight: 58,
      rowExtent: 44,
      min: 4,
      max: 13,
    );
    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                SecondaryHeader(title: tr('最近变动'), subtitle: tr('成员加入与离开记录')),
                const SizedBox(height: 8),
                Expanded(
                  child: eventsAsync.when(
                    loading: () => const ListSkeleton(rows: 7, rowHeight: 38),
                    error: (error, stack) => GlassPanel(
                      child: EmptyState(
                        icon: Icons.error_outline_rounded,
                        title: tr('成员数据读取失败'),
                        action: TextButton(
                          onPressed: () => ref.invalidate(memberEventsProvider),
                          child: Text(tr('重试')),
                        ),
                      ),
                    ),
                    data: (events) {
                      if (events.isEmpty) {
                        return GlassPanel(
                          child: EmptyState(
                            icon: Icons.timeline_rounded,
                            title: tr('最近没有成员加入或离开。'),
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
                                        height: 38,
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
