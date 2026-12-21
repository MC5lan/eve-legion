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

    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: AppColors.surfaceHigh,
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
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('军团成员'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr('成员加入与离开由主机定时对比完整名单生成。'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppSearchField(
                    controller: _searchController,
                    hintText: tr('搜索成员、角色、头衔或 ID'),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      FilterPill(
                        label: tr('全部'),
                        selected: _filter == 0,
                        onTap: () => setState(() => _filter = 0),
                      ),
                      const SizedBox(width: 8),
                      FilterPill(
                        label: tr('活跃'),
                        selected: _filter == 1,
                        onTap: () => setState(() => _filter = 1),
                      ),
                      const SizedBox(width: 8),
                      FilterPill(
                        label: tr('离开'),
                        selected: _filter == 2,
                        onTap: () => setState(() => _filter = 2),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ..._memberSlivers(membersAsync, rolesByCharacter, titlesByCharacter),
          if (events.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              sliver: SliverToBoxAdapter(
                child: GlassPanel(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('最近变动'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      for (final event in events.take(6))
                        _EventRow(event: event),
                    ],
                  ),
                ),
              ),
            )
          else
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }

  List<Widget> _memberSlivers(
    AsyncValue<List<HostMember>> membersAsync,
    Map<String, Set<String>> rolesByCharacter,
    Map<String, Set<String>> titlesByCharacter,
  ) {
    return membersAsync.when(
      data: (members) {
        if (members.isEmpty) {
          return [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.groups_outlined,
                  title: tr('还没有同步成员'),
                  message: tr('返回指挥舱授权军团数据并执行一次同步，成员名单会出现在这里。'),
                ),
              ),
            ),
          ];
        }
        final query = _query.trim().toLowerCase();
        final filtered = [
          for (final member in members)
            if (_matches(member, query, rolesByCharacter, titlesByCharacter) &&
                (_filter == 0 ||
                    (_filter == 1 && member.isActive) ||
                    (_filter == 2 && !member.isActive)))
              member,
        ];
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            sliver: SliverToBoxAdapter(
              child: Text(
                query.isEmpty && _filter == 0
                    ? trf('全部角色 · {0}', [members.length])
                    : trf('显示 {0} / {1} 条', [filtered.length, members.length]),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: tr('没有匹配的成员'),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
        ];
      },
      loading: () => const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
      error: (error, stack) => [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverToBoxAdapter(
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
      ],
    );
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
    final color = joined ? AppColors.success : AppColors.textMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            joined
                ? Icons.person_add_alt_1_outlined
                : Icons.person_remove_alt_1_outlined,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${event.name ?? trf('角色 {0}', [event.characterId])} ${eventLabel(event.eventType)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 11),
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
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();
    final roleList = roles.toList()..sort();
    final titleList = titles.toList()..sort();
    final chips = <Widget>[
      for (final role in roleList.take(2))
        Pill(
          label: role,
          color: role == 'Director' ? AppColors.amber : AppColors.secondary,
        ),
      for (final title in titleList.take(titleList.length > 2 ? 1 : 2))
        Pill(label: title, color: AppColors.accent),
    ];
    final hiddenCount =
        (roleList.length > 2 ? roleList.length - 2 : 0) +
        (titleList.length > (titleList.length > 2 ? 1 : 2)
            ? titleList.length - (titleList.length > 2 ? 1 : 2)
            : 0);

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EvePortrait(
              characterId: member.characterId,
              size: 40,
              fallback: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceHigh,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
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
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: member.isActive
                                ? AppColors.text
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PulsePill(active: member.isActive),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    member.isActive
                        ? trf('最近出现 {0}', [formatRelative(member.lastSeenAt)])
                        : trf('已离开 · {0}', [formatRelative(member.lastSeenAt)]),
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 11,
                    ),
                  ),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        ...chips,
                        if (hiddenCount > 0)
                          Pill(
                            label: '+$hiddenCount',
                            color: AppColors.textFaint,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PulsePill extends StatelessWidget {
  const PulsePill({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.success : AppColors.textFaint;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          active ? tr('活跃') : tr('离开'),
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
