import 'package:eve_client/eve_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/space_backdrop.dart';
import 'member_permissions_screen.dart';
import '../../l10n/l10n.dart';

class WorkspaceAdminScreen extends ConsumerStatefulWidget {
  const WorkspaceAdminScreen({super.key});

  @override
  ConsumerState<WorkspaceAdminScreen> createState() =>
      _WorkspaceAdminScreenState();
}

class _WorkspaceAdminScreenState extends ConsumerState<WorkspaceAdminScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _creatingInvite = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.isAdmin) {
      return const _NotAdminScreen();
    }
    final membersAsync = ref.watch(workspaceMembersProvider);
    final currentAccountId = session.profile?.accountId;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: AppColors.surfaceHigh,
            onRefresh: _refreshMembers,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
                        tr('工作区管理'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  trf('{0} · {1}。邀请管理员、查看成员，并设置只针对单个模块的例外授权。', [
                    workspace.ticker,
                    workspace.corporationName,
                  ]),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.secondary.withValues(
                                alpha: 0.10,
                              ),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              Icons.person_add_alt_1_rounded,
                              color: AppColors.secondary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('邀请新成员'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  tr('邀请码一次性使用，过期时间会在创建后显示。'),
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr(
                          '管理员邀请会授予工作区管理能力：邀请、设置例外授权、查看和撤销数据源；它不会改变游戏角色决定的默认数据可见范围。对方仍需要自己的 EVE 登录，远程主机还需要自己的 SSH 访问。',
                        ),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _creatingInvite || session.busy
                              ? null
                              : () => _createInvite(asAdmin: true),
                          icon: const Icon(Icons.admin_panel_settings_outlined),
                          label: Text(tr('创建管理员邀请')),
                        ),
                      ),
                      const SizedBox(height: 9),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _creatingInvite || session.busy
                              ? null
                              : () => _createInvite(asAdmin: false),
                          icon: const Icon(Icons.group_add_outlined),
                          label: Text(tr('创建成员邀请')),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SectionTitle(
                  tr('工作区成员'),
                  trailing: IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tr('刷新成员'),
                    onPressed: () => ref.invalidate(workspaceMembersProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('点开成员可以查看每个数据模块的可见性，并设置“跟随游戏角色 / 允许 / 拒绝”例外。'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                AppSearchField(
                  controller: _searchController,
                  hintText: tr('搜索成员姓名、ID 或角色'),
                  onChanged: (value) => setState(() => _query = value),
                ),
                const SizedBox(height: 12),
                membersAsync.when(
                  data: (members) {
                    if (members.isEmpty) {
                      return EmptyState(
                        icon: Icons.group_outlined,
                        title: tr('还没有工作区成员。'),
                      );
                    }
                    final query = _query.trim().toLowerCase();
                    final filtered = [
                      for (final member in members)
                        if (query.isEmpty ||
                            [
                              member.characterName,
                              member.accountId,
                              member.characterId,
                              ...member.gameRoles,
                            ].any(
                              (field) => field.toLowerCase().contains(query),
                            ))
                          member,
                    ];
                    if (filtered.isEmpty) {
                      return EmptyState(
                        icon: Icons.search_off_rounded,
                        title: tr('没有匹配的成员'),
                      );
                    }
                    return Column(
                      children: [
                        for (final member in filtered)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _WorkspaceMemberCard(
                              member: member,
                              isCurrent: member.accountId == currentAccountId,
                              onTap: () => _openMember(member),
                            ),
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
                        Text(
                          tr('成员列表读取失败'),
                          style: TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          error is HostApiException
                              ? error.message
                              : tr('主机暂时没有响应。'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(workspaceMembersProvider),
                          child: Text(tr('重试')),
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

  Future<void> _refreshMembers() async {
    ref.invalidate(workspaceMembersProvider);
    try {
      await ref.read(workspaceMembersProvider.future);
    } on Object {
      // The provider renders its own error state.
    }
  }

  Future<void> _openMember(WorkspaceMember member) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberPermissionsScreen(accountId: member.accountId),
      ),
    );
  }

  Future<void> _createInvite({required bool asAdmin}) async {
    if (_creatingInvite) return;
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    setState(() => _creatingInvite = true);
    try {
      final invite = await ref
          .read(appServicesProvider)
          .host
          .createInvite(workspace.id, isAdmin: asAdmin);
      if (!mounted) return;
      await _showInvite(invite, asAdmin: asAdmin);
    } on HostApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _creatingInvite = false);
    }
  }

  Future<void> _showInvite(HostInvite invite, {required bool asAdmin}) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(asAdmin ? tr('管理员邀请码') : tr('成员邀请码')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('把邀请码发给对方。对方在 App 的“选择军团工作区”页面使用邀请码加入。')),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.voidSpace,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                ),
                child: SelectableText(
                  invite.code,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                trf('有效期至 {0}。邀请码只显示这一次，主机只保存它的哈希。', [
                  formatDateTime(invite.expiresAt),
                ]),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
              if (asAdmin) ...[
                const SizedBox(height: 10),
                Text(
                  tr('对方加入后成为工作区管理员；数据可见范围仍以对方的 EVE 游戏角色为准。'),
                  style: TextStyle(
                    color: AppColors.amber,
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: invite.code));
              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
                _showMessage(tr('邀请码已复制。'));
              }
            },
            child: Text(tr('复制邀请码')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('完成')),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _WorkspaceMemberCard extends StatelessWidget {
  const _WorkspaceMemberCard({
    required this.member,
    required this.isCurrent,
    required this.onTap,
  });

  final WorkspaceMember member;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final visibleRoles = [for (final role in member.gameRoles) role]..sort();
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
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
                    member.characterName.isEmpty
                        ? '?'
                        : member.characterName[0].toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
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
                            member.characterName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (member.isAdmin)
                          Pill(label: tr('管理员'), color: AppColors.secondary),
                        if (isCurrent) ...[
                          const SizedBox(width: 5),
                          Pill(label: tr('我'), color: AppColors.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      trf('可见 {0} 个模块 · 加入于 {1}{2}', [
                        member.effectiveModules.length,
                        formatRelative(member.joinedAt),
                        member.isCorpMember ? '' : tr(' · 非军团成员'),
                      ]),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                    if (visibleRoles.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final role in visibleRoles.take(4))
                            Pill(label: role, color: AppColors.textMuted),
                          if (visibleRoles.length > 4)
                            Pill(
                              label: '+${visibleRoles.length - 4}',
                              color: AppColors.textFaint,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6, left: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textFaint,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotAdminScreen extends StatelessWidget {
  const _NotAdminScreen();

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
                GlassPanel(
                  child: Text(
                    tr('只有工作区管理员可以邀请成员和设置例外授权。'),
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
