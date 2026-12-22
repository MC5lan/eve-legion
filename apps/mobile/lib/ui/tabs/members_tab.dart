import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';

class MembersTab extends ConsumerStatefulWidget {
  const MembersTab({super.key});

  @override
  ConsumerState<MembersTab> createState() => _MembersTabState();
}

class _MembersTabState extends ConsumerState<MembersTab> {
  final _searchController = TextEditingController();
  String _query = '';
  int _filter = 0; // 0 all, 1 active, 2 left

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
    if (!workspace.canView('members')) {
      return ModuleLocked(title: tr('成员'), roles: workspace.gameRoles);
    }

    final membersAsync = ref.watch(membersProvider);
    final eventsAsync = ref.watch(memberEventsProvider);
    final events = eventsAsync.asData?.value ?? const <HostMemberEvent>[];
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

    final members = membersAsync.asData?.value ?? const <HostMember>[];
    final activeCount = members.where((member) => member.isActive).length;
    final leftCount = members.length - activeCount;

    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: Colors.white,
      onRefresh: () async {
        ref.invalidate(membersProvider);
        ref.invalidate(memberEventsProvider);
        ref.invalidate(memberRolesProvider);
        ref.invalidate(memberTitlesProvider);
        ref.invalidate(titlesProvider);
        try {
          await ref.read(membersProvider.future);
        } on Object {
          // The provider error state is shown below.
        }
      },
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Reveal(
                    index: 2,
                    child: AppSearchField(
                      controller: _searchController,
                      hintText: tr('搜索成员、角色、头衔或 ID'),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Reveal(
                    index: 3,
                    child: AppSegmented<int>(
                      selected: _filter,
                      onChanged: (value) => setState(() => _filter = value),
                      segments: [
                        AppSegment(value: 0, label: tr('全部')),
                        AppSegment(value: 1, label: tr('活跃')),
                        AppSegment(value: 2, label: tr('离开')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _query.trim().isEmpty && _filter == 0
                              ? trf('全部角色 · {0}', [members.length])
                              : trf('显示 {0} / {1} 条', [
                                  _filteredMembers(
                                    members,
                                    rolesByCharacter,
                                    titlesByCharacter,
                                  ).length,
                                  members.length,
                                ]),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (members.isNotEmpty)
                        Text(
                          trf('{0} 位活跃', [activeCount]) +
                              (leftCount > 0
                                  ? ' · $leftCount ${tr('离开')}'
                                  : ''),
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ...membersAsync.when(
            data: (loaded) {
              if (loaded.isEmpty) {
                return [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                    sliver: SliverToBoxAdapter(
                      child: GlassPanel(
                        child: EmptyState(
                          icon: Icons.groups_outlined,
                          title: tr('还没有同步成员'),
                          message: tr('返回指挥舱授权军团数据并执行一次同步，成员名单会出现在这里。'),
                        ),
                      ),
                    ),
                  ),
                ];
              }
              final filtered = _filteredMembers(
                loaded,
                rolesByCharacter,
                titlesByCharacter,
              );
              if (filtered.isEmpty) {
                return [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 18, 24, 110),
                    sliver: SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.search_off_rounded,
                        title: tr('没有匹配的成员'),
                      ),
                    ),
                  ),
                ];
              }
              return [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _MemberTile(
                        member: filtered[index],
                        roles:
                            rolesByCharacter[filtered[index].characterId] ??
                            const {},
                        titles:
                            titlesByCharacter[filtered[index].characterId] ??
                            const {},
                      ),
                    ),
                  ),
                ),
                if (events.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
                    sliver: SliverToBoxAdapter(
                      child: GlassPanel(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.timeline_rounded,
                                  size: 17,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  tr('最近变动'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            for (final event in events.take(6))
                              _EventRow(event: event),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  const SliverPadding(padding: EdgeInsets.only(bottom: 110)),
              ];
            },
            loading: () => [
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 110),
                sliver: SliverToBoxAdapter(child: ListSkeleton(rows: 6)),
              ),
            ],
            error: (error, stack) => [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                sliver: SliverToBoxAdapter(
                  child: GlassPanel(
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
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<HostMember> _filteredMembers(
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

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final HostMemberEvent event;

  @override
  Widget build(BuildContext context) {
    final joined = event.eventType == 'joined';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            joined
                ? Icons.person_add_alt_1_outlined
                : Icons.person_remove_alt_1_outlined,
            size: 16,
            color: joined ? AppColors.success : AppColors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${event.name ?? trf('角色 {0}', [event.characterId])} ${eventLabel(event.eventType)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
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
    final roleList = roles.toList()..sort();
    final titleList = titles.toList()..sort();
    final chipWidgets = <Widget>[
      for (final role in roleList.take(2))
        Pill(
          label: role,
          color: role == 'Director' ? AppColors.amber : AppColors.secondary,
        ),
      for (final title in titleList.take(titleList.length > 2 ? 1 : 2))
        Pill(label: title, color: AppColors.accent),
    ];
    final shownRoles = roleList.length > 2 ? 2 : roleList.length;
    final titleTake = titleList.length > 2 ? 1 : titleList.length;
    final hiddenCount =
        (roleList.length - shownRoles) + (titleList.length - titleTake);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line, width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line, width: 0.8),
            ),
            child: EvePortrait(
              characterId: member.characterId,
              size: 44,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                          color: member.isActive
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PresenceLabel(active: member.isActive),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  member.isActive
                      ? trf('最近出现 {0}', [formatRelative(member.lastSeenAt)])
                      : trf('已离开 · {0}', [formatRelative(member.lastSeenAt)]),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (chipWidgets.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      ...chipWidgets,
                      if (hiddenCount > 0)
                        Pill(
                          label: '+$hiddenCount',
                          color: AppColors.textMuted,
                          dimmed: true,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PresenceLabel extends StatelessWidget {
  const _PresenceLabel({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.success : AppColors.textFaint;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          active ? tr('活跃') : tr('离开'),
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
