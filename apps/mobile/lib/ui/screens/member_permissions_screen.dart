import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';
import '../../l10n/l10n.dart';

class MemberPermissionsScreen extends ConsumerStatefulWidget {
  const MemberPermissionsScreen({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<MemberPermissionsScreen> createState() =>
      _MemberPermissionsScreenState();
}

class _MemberPermissionsScreenState
    extends ConsumerState<MemberPermissionsScreen> {
  String? _busyModule;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.isAdmin) {
      return const _PermissionDeniedScreen();
    }
    final membersAsync = ref.watch(workspaceMembersProvider);
    final currentAccountId = session.profile?.accountId;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: membersAsync.when(
            data: (members) {
              WorkspaceMember? member;
              for (final item in members) {
                if (item.accountId == widget.accountId) {
                  member = item;
                  break;
                }
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _Header(
                    workspaceName: workspace.corporationName,
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                  if (member == null)
                    GlassPanel(
                      child: Text(
                        tr('这个成员已不在工作区中，请返回成员列表刷新。'),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                          height: 1.5,
                        ),
                      ),
                    )
                  else ...[
                    _MemberSummaryCard(
                      member: member,
                      isCurrent: member.accountId == currentAccountId,
                    ),
                    if (!member.isCorpMember) ...[
                      const SizedBox(height: 12),
                      GlassPanel(
                        glowColor: AppColors.amber,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 17,
                              color: AppColors.amber,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tr(
                                  '该成员当前角色不在这个军团内。游戏成员身份是数据可见性的前提，即使设置了“允许”例外也不会开放数据。',
                                ),
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SectionLabel(tr('例外授权')),
                    const SizedBox(height: 7),
                    Text(
                      tr('每个模块只能选择一种来源。恢复“跟随角色”会删除 App 例外，回到 EVE 游戏角色的默认规则。'),
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassPanel(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Column(
                        children: [
                          for (var i = 0; i < dataModuleOrder.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _ModuleOverrideRow(
                              module: dataModuleOrder[i],
                              member: member,
                              busy: _busyModule == dataModuleOrder[i],
                              disabled:
                                  _busyModule != null &&
                                  _busyModule != dataModuleOrder[i],
                              onEffect: (effect) => _setOverride(
                                member!,
                                dataModuleOrder[i],
                                effect,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr('例外授权只影响主机返回的数据范围，不改变 EVE 游戏内的军团职位。所有修改会写入主机审计日志。'),
                      style: TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 10.5,
                        height: 1.55,
                      ),
                    ),
                  ],
                ],
              );
            },
            loading: () => ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _Header(
                  workspaceName: workspace.corporationName,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                const GlassPanel(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(22),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ),
              ],
            ),
            error: (error, stack) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _Header(
                  workspaceName: workspace.corporationName,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('成员信息读取失败'),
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setOverride(
    WorkspaceMember member,
    String module,
    String effectName,
  ) async {
    if (_busyModule != null) return;
    final session = ref.read(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return;
    setState(() => _busyModule = module);
    try {
      await ref
          .read(appServicesProvider)
          .host
          .setOverride(
            workspaceId: workspace.id,
            accountId: member.accountId,
            moduleName: module,
            effect: effectName,
          );
      final isSelf =
          ref.read(sessionControllerProvider).profile?.accountId ==
          member.accountId;
      if (isSelf) {
        final ok = await ref
            .read(sessionControllerProvider.notifier)
            .refreshWorkspace();
        if (!ok && mounted) {
          final error = ref.read(sessionControllerProvider).error;
          if (error != null) _showMessage(error);
        }
      }
      invalidateWorkspaceData(ref);
      if (mounted) {
        _showMessage('${moduleLabel(module)}：${_effectLabel(effectName)}');
      }
      try {
        await ref.read(workspaceMembersProvider.future);
      } on Object {
        // The member page shows the provider error state if reloading fails.
      }
    } on HostApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _busyModule = null);
    }
  }

  String _effectLabel(String effect) => switch (effect) {
    'allow' => tr('已设为例外允许'),
    'deny' => tr('已设为例外拒绝'),
    _ => tr('已恢复跟随游戏角色'),
  };

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.workspaceName, required this.onBack});

  final String workspaceName;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: tr('返回'),
              visualDensity: VisualDensity.compact,
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                tr('例外授权'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          trf('{0} · 只覆盖选中的模块，默认仍跟随 EVE 游戏角色。', [workspaceName]),
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _MemberSummaryCard extends StatelessWidget {
  const _MemberSummaryCard({required this.member, required this.isCurrent});

  final WorkspaceMember member;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final roles = [...member.gameRoles]..sort();
    return GlassPanel(
      glowColor: AppColors.secondary,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.secondary.withValues(alpha: 0.12),
              border: Border.all(
                color: AppColors.secondary.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              member.characterName.isEmpty
                  ? '?'
                  : member.characterName[0].toUpperCase(),
              style: const TextStyle(
                color: AppColors.secondary,
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        member.characterName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (member.isAdmin)
                      Pill(label: tr('管理员'), color: AppColors.secondary),
                    if (isCurrent) ...[
                      const SizedBox(width: 6),
                      Pill(label: tr('我'), color: AppColors.accent),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  trf('工作区成员 · {0}加入', [formatRelative(member.joinedAt)]),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                  ),
                ),
                const SizedBox(height: 8),
                if (roles.isEmpty)
                  Pill(label: tr('无特殊军团角色'), color: AppColors.textMuted)
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final role in roles) Pill(label: role)],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleOverrideRow extends StatelessWidget {
  const _ModuleOverrideRow({
    required this.module,
    required this.member,
    required this.busy,
    required this.disabled,
    required this.onEffect,
  });

  final String module;
  final WorkspaceMember member;
  final bool busy;
  final bool disabled;
  final ValueChanged<String> onEffect;

  @override
  Widget build(BuildContext context) {
    final override = member.overrides[module];
    final effective = member.effectiveModules.contains(module);
    final locked = disabled || busy;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  moduleLabel(module),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Pill(
                label: effective ? tr('当前可见') : tr('当前不可见'),
                color: effective ? AppColors.success : AppColors.textMuted,
                icon: effective
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            trf('游戏角色默认需要：{0}', [moduleRequirement(module)]),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text(tr('跟随角色')),
                selected: override == null,
                visualDensity: VisualDensity.compact,
                onSelected: locked ? null : (_) => onEffect('auto'),
              ),
              ChoiceChip(
                label: Text(tr('允许')),
                selected: override == 'allow',
                visualDensity: VisualDensity.compact,
                onSelected: locked ? null : (_) => onEffect('allow'),
              ),
              ChoiceChip(
                label: Text(tr('拒绝')),
                selected: override == 'deny',
                visualDensity: VisualDensity.compact,
                onSelected: locked ? null : (_) => onEffect('deny'),
              ),
              if (busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            override == null
                ? tr('来源：EVE 游戏角色')
                : override == 'allow'
                ? tr('来源：App 例外 · 允许')
                : tr('来源：App 例外 · 拒绝'),
            style: TextStyle(
              color: override == null
                  ? AppColors.textFaint
                  : override == 'allow'
                  ? AppColors.success
                  : AppColors.danger,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionDeniedScreen extends StatelessWidget {
  const _PermissionDeniedScreen();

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
                    tr('只有工作区管理员可以修改成员的数据范围例外。'),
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
