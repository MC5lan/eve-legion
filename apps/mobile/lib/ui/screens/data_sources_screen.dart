import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

/// Secondary window for EVE data-source authorizations, paged so the window
/// itself never needs vertical scrolling.
class DataSourcesScreen extends ConsumerStatefulWidget {
  const DataSourcesScreen({super.key});

  @override
  ConsumerState<DataSourcesScreen> createState() => _DataSourcesScreenState();
}

class _DataSourcesScreenState extends ConsumerState<DataSourcesScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    final profile = session.profile;
    if (workspace == null || profile == null) return const SizedBox.shrink();
    final authzAsync = ref.watch(authorizationsProvider);

    String characterName(String id) {
      for (final character in profile.characters) {
        if (character.characterId == id) return character.name;
      }
      return trf('角色 {0}', [id]);
    }

    final rows = fixedPageRows(
      context,
      fixedHeight: 210,
      rowExtent: 48,
      min: 2,
      max: 7,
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
                  title: tr('数据源'),
                  subtitle: tr('管理团队与个人的 EVE 数据授权'),
                  trailing: IconButton(
                    tooltip: tr('刷新'),
                    onPressed: () => ref.invalidate(authorizationsProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 8),
                GlassPanel(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  radius: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        workspace.isAdmin
                            ? tr('管理团队的 EVE 数据授权；授权 token 只保存在主机内核并加密存储。')
                            : tr(
                                '数据源由工作区管理员维护；你也可以用自己的 EVE 角色授权数据。可见范围跟随游戏角色。',
                              ),
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              onPressed: session.busy
                                  ? null
                                  : () => authorizeWorkspaceData(context, ref),
                              icon: const Icon(
                                Icons.verified_user_outlined,
                                size: 16,
                              ),
                              label: Text(
                                tr('授权 EVE 数据'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (workspace.isAdmin) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: session.busy
                                    ? null
                                    : () => syncWorkspaceNow(context, ref),
                                icon: const Icon(
                                  Icons.cloud_sync_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  tr('立即同步'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: authzAsync.when(
                    loading: () => const ListSkeleton(rows: 3, rowHeight: 42),
                    error: (error, stack) => GlassPanel(
                      child: EmptyState(
                        icon: Icons.error_outline_rounded,
                        title: tr('暂时无法读取数据源列表。'),
                        action: TextButton(
                          onPressed: () =>
                              ref.invalidate(authorizationsProvider),
                          child: Text(tr('重试')),
                        ),
                      ),
                    ),
                    data: (authorizations) {
                      if (authorizations.isEmpty) {
                        return GlassPanel(
                          child: EmptyState(
                            icon: Icons.hub_outlined,
                            title: tr('还没有数据源授权。'),
                            message: tr('管理员需要授权一个拥有军团数据权限的 EVE 角色，主机才能开始同步。'),
                          ),
                        );
                      }
                      final pageCount = (authorizations.length / rows).ceil();
                      final page = _page.clamp(0, pageCount - 1);
                      final start = page * rows;
                      final slice = authorizations.sublist(
                        start,
                        (start + rows).clamp(0, authorizations.length),
                      );
                      return Column(
                        children: [
                          Expanded(
                            child: PagedSwitcher(
                              page: page,
                              child: Column(
                                children: [
                                  for (final authorization in slice)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: SizedBox(
                                        height: 42,
                                        child: _AuthorizationRow(
                                          authorization: authorization,
                                          characterName: characterName(
                                            authorization.characterId,
                                          ),
                                          onRevoke: () => _revoke(
                                            authorization,
                                            characterName(
                                              authorization.characterId,
                                            ),
                                          ),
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

  Future<void> _revoke(HostAuthorization authorization, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('撤销数据源？')),
        content: Text(trf('撤销 {0} 的 EVE 数据授权后，主机将不能再使用这个角色同步军团数据。', [name])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('撤销')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final workspace = ref.read(sessionControllerProvider).workspace;
    if (workspace == null) return;
    try {
      await ref
          .read(appServicesProvider)
          .host
          .revokeAuthorization(
            workspaceId: workspace.id,
            authorizationId: authorization.id,
          );
      if (!mounted) return;
      ref.invalidate(authorizationsProvider);
      ref.invalidate(syncStatusProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('数据源授权已撤销。'))));
    } on HostApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class _AuthorizationRow extends StatelessWidget {
  const _AuthorizationRow({
    required this.authorization,
    required this.characterName,
    required this.onRevoke,
  });

  final HostAuthorization authorization;
  final String characterName;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 6, right: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          EvePortrait(
            characterId: authorization.characterId,
            size: 30,
            borderRadius: BorderRadius.circular(15),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  characterName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  trf('{0} 个数据权限 · {1}', [
                    authorization.scopes.length,
                    authorization.status,
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onRevoke,
            icon: const Icon(Icons.delete_outline_rounded, size: 17),
            color: AppColors.danger,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFFFF1F0),
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
            ),
            tooltip: tr('撤销'),
          ),
        ],
      ),
    );
  }
}
