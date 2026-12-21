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

class MembersTab extends ConsumerWidget {
  const MembersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('members')) {
      return ModuleLocked(title: '成员', roles: workspace.gameRoles);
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
        title.titleId: title.name.isEmpty ? '头衔 #${title.titleId}' : title.name,
    };
    final titlesByCharacter = {
      for (final assignment in memberTitles)
        assignment.characterId: {
          for (final id in assignment.titleIds) titleNames[id] ?? '头衔 #$id',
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
          // The provider error state is shown by the sliver below.
        }
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('ROSTER'),
                  const SizedBox(height: 7),
                  const Text(
                    '军团成员',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    '成员加入与离开由主机定时对比完整名单生成。',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  if (events.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.timeline_rounded,
                                size: 17,
                                color: AppColors.accent,
                              ),
                              SizedBox(width: 8),
                              Text(
                                '最近变动',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          for (final event in events.take(6)) _EventRow(event),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          ..._memberSlivers(
            ref,
            membersAsync,
            rolesByCharacter,
            titlesByCharacter,
            context,
          ),
        ],
      ),
    );
  }

  List<Widget> _memberSlivers(
    WidgetRef ref,
    AsyncValue<List<HostMember>> membersAsync,
    Map<String, Set<String>> rolesByCharacter,
    Map<String, Set<String>> titlesByCharacter,
    BuildContext context,
  ) {
    return membersAsync.when(
      data: (members) {
        if (members.isEmpty) {
          return [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
              sliver: SliverToBoxAdapter(
                child: GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '还没有同步成员',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '返回指挥舱授权军团数据并执行一次同步，成员名单会出现在这里。',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ];
        }
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '全部角色 · ${members.length}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.vertical_align_bottom_rounded,
                    size: 14,
                    color: AppColors.textFaint,
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
            sliver: SliverList.builder(
              itemCount: members.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _MemberTile(
                  member: members[index],
                  roles:
                      rolesByCharacter[members[index].characterId] ?? const {},
                  titles:
                      titlesByCharacter[members[index].characterId] ?? const {},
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
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
          sliver: SliverToBoxAdapter(
            child: GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '成员数据读取失败',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error is HostApiException ? error.message : '主机暂时没有响应。',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => ref.invalidate(membersProvider),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event);

  final HostMemberEvent event;

  @override
  Widget build(BuildContext context) {
    final joined = event.eventType == 'joined';
    final color = joined ? AppColors.success : AppColors.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(
              joined
                  ? Icons.person_add_alt_1_rounded
                  : Icons.person_remove_alt_1_rounded,
              size: 14,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${event.name ?? '角色 ${event.characterId}'} ${eventLabel(event.eventType)}',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Text(
            formatRelative(event.detectedAt),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 10.5),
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
    final name = member.name ?? '角色 ${member.characterId}';
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();
    final hue = (member.characterId.hashCode % 3).abs();
    final accent = switch (hue) {
      0 => AppColors.accent,
      1 => AppColors.secondary,
      _ => AppColors.amber,
    };
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      radius: 18,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: member.isActive ? 0.12 : 0.05),
              border: Border.all(
                color: accent.withValues(alpha: member.isActive ? 0.32 : 0.12),
              ),
            ),
            child: Text(
              initial,
              style: TextStyle(
                color: member.isActive ? accent : AppColors.textFaint,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: member.isActive
                        ? AppColors.text
                        : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  member.isActive
                      ? '最近出现 ${formatRelative(member.lastSeenAt)}'
                      : '已离开 · ${formatRelative(member.lastSeenAt)}',
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 10.5,
                  ),
                ),
                if (roles.isNotEmpty || titles.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final role in (roles.toList()..sort()).take(4))
                        Pill(
                          label: role,
                          color: role == 'Director'
                              ? AppColors.amber
                              : AppColors.secondary,
                        ),
                      if (roles.length > 4)
                        Pill(
                          label: '+${roles.length - 4}',
                          color: AppColors.textFaint,
                        ),
                      for (final title in (titles.toList()..sort()).take(3))
                        Pill(
                          label: title,
                          color: AppColors.accent,
                          icon: Icons.workspace_premium_outlined,
                        ),
                      if (titles.length > 3)
                        Pill(
                          label: '+${titles.length - 3}',
                          color: AppColors.textFaint,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          PulsePill(active: member.isActive),
        ],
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            active ? '活跃' : '离开',
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
