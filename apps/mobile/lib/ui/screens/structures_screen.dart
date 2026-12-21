import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/structure_status.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/eve_image.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class StructuresScreen extends ConsumerStatefulWidget {
  const StructuresScreen({super.key});

  @override
  ConsumerState<StructuresScreen> createState() => _StructuresScreenState();
}

class _StructuresScreenState extends ConsumerState<StructuresScreen> {
  final _searchController = TextEditingController();
  String _query = '';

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
    if (!workspace.canView('structures')) {
      return ModuleLocked(title: tr('建筑与燃料'), roles: workspace.gameRoles);
    }
    final structuresAsync = ref.watch(structuresProvider);

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: AppColors.surfaceHigh,
            onRefresh: () async {
              ref.invalidate(structuresProvider);
              try {
                await ref.read(structuresProvider.future);
              } on Object {
                // The error panel below renders the failure.
              }
            },
            child: structuresAsync.when(
              data: (structures) {
                final sorted = [...structures]
                  ..sort((a, b) {
                    final fa = a.fuelExpires;
                    final fb = b.fuelExpires;
                    if (fa == null && fb == null) return 0;
                    if (fa == null) return 1;
                    if (fb == null) return -1;
                    return fa.compareTo(fb);
                  });
                final query = _query.trim().toLowerCase();
                final filtered = [
                  for (final structure in sorted)
                    if (_matches(structure, query)) structure,
                ];
                var urgent = 0;
                var soon = 0;
                for (final structure in sorted) {
                  final severity = describeFuel(structure.fuelExpires).severity;
                  if (severity == FuelSeverity.depleted ||
                      severity == FuelSeverity.critical) {
                    urgent++;
                  } else if (severity == FuelSeverity.soon) {
                    soon++;
                  }
                }
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                  children: [
                    _ScreenHeader(
                      title: tr('建筑与燃料'),
                      onBack: () => Navigator.of(context).maybePop(),
                      trailing: workspace.isAdmin
                          ? TextButton.icon(
                              onPressed: session.busy
                                  ? null
                                  : () => syncWorkspaceNow(context, ref),
                              icon: const Icon(
                                Icons.cloud_sync_outlined,
                                size: 17,
                              ),
                              label: Text(tr('同步')),
                            )
                          : null,
                    ),
                    Text(
                      trf('{0} · 燃料到期时间来自主机最近的建筑同步。', [workspace.ticker]),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (structures.isEmpty)
                      EmptyState(
                        icon: Icons.apartment_outlined,
                        title: tr('还没有同步到军团建筑'),
                        message: tr(
                          '还没有同步到军团建筑。拥有 Station_Manager 或 Director 角色的数据源同步后，这里会显示建筑与燃料状态。',
                        ),
                      )
                    else ...[
                      if (structures.isNotEmpty) ...[
                        AppSearchField(
                          controller: _searchController,
                          hintText: tr('搜索建筑名称、类型或星系'),
                          onChanged: (value) => setState(() => _query = value),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _FuelSummary(
                        total: sorted.length,
                        urgent: urgent,
                        soon: soon,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              query.isEmpty
                                  ? trf('建筑总数 {0} 座', [sorted.length])
                                  : trf('显示 {0} / {1} 条', [
                                      filtered.length,
                                      sorted.length,
                                    ]),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            tr('按燃料到期排序'),
                            style: const TextStyle(
                              color: AppColors.textFaint,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (filtered.isEmpty)
                        EmptyState(
                          icon: Icons.search_off_rounded,
                          title: tr('没有匹配的建筑'),
                        )
                      else
                        for (final structure in filtered)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _StructureCard(structure: structure),
                          ),
                    ],
                  ],
                );
              },
              loading: () => ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                children: [
                  _ScreenHeader(
                    title: tr('建筑与燃料'),
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(height: 40),
                  const Center(child: CircularProgressIndicator()),
                ],
              ),
              error: (error, stack) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                children: [
                  _ScreenHeader(
                    title: tr('建筑与燃料'),
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(height: 12),
                  EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: tr('建筑数据读取失败'),
                    message: error is HostApiException
                        ? error.message
                        : tr('主机暂时没有响应。'),
                    action: TextButton(
                      onPressed: () => ref.invalidate(structuresProvider),
                      child: Text(tr('重试')),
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

  bool _matches(HostStructure structure, String query) {
    if (query.isEmpty) return true;
    final fields = [
      structure.name ?? '',
      structure.typeName ?? '',
      structure.typeId,
      structure.systemName ?? '',
      structure.systemId,
      structureStateLabel(structure.state),
    ];
    return fields.any((field) => field.toLowerCase().contains(query));
  }
}

class _ScreenHeader extends StatelessWidget {
  const _ScreenHeader({
    required this.title,
    required this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: tr('返回'),
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
        ?trailing,
      ],
    );
  }
}

class _FuelSummary extends StatelessWidget {
  const _FuelSummary({
    required this.total,
    required this.urgent,
    required this.soon,
  });

  final int total;
  final int urgent;
  final int soon;

  @override
  Widget build(BuildContext context) {
    final Color color;
    final IconData icon;
    final String title;
    final String detail;
    if (urgent > 0) {
      color = AppColors.danger;
      icon = Icons.warning_amber_rounded;
      title = trf('{0} 座建筑燃料紧急或已耗尽', [urgent]);
      detail = tr('建议尽快安排补充燃料，避免建筑进入低功率状态。');
    } else if (soon > 0) {
      color = AppColors.amber;
      icon = Icons.schedule_rounded;
      title = trf('{0} 座建筑将在 7 天内耗尽燃料', [soon]);
      detail = tr('建议近期安排补充燃料。');
    } else {
      color = AppColors.success;
      icon = Icons.verified_outlined;
      title = tr('全部建筑燃料充足');
      detail = tr('当前没有 7 天内需要补充燃料的建筑。');
    }
    return GlassPanel(
      glowColor: color,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            children: [
              Expanded(
                child: _FuelMetric(label: tr('建筑总数'), value: '$total'),
              ),
              Container(width: 1, height: 26, color: AppColors.line),
              Expanded(
                child: _FuelMetric(
                  label: tr('燃料告急'),
                  value: '$urgent',
                  color: urgent > 0 ? AppColors.danger : AppColors.success,
                ),
              ),
              Container(width: 1, height: 26, color: AppColors.line),
              Expanded(
                child: _FuelMetric(
                  label: tr('7 天内'),
                  value: '$soon',
                  color: soon > 0 ? AppColors.amber : AppColors.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FuelMetric extends StatelessWidget {
  const _FuelMetric({
    required this.label,
    required this.value,
    this.color = AppColors.text,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      ],
    );
  }
}

class _StructureCard extends StatelessWidget {
  const _StructureCard({required this.structure});

  final HostStructure structure;

  @override
  Widget build(BuildContext context) {
    final fuel = describeFuel(structure.fuelExpires);
    final fuelColor = switch (fuel.severity) {
      FuelSeverity.depleted || FuelSeverity.critical => AppColors.danger,
      FuelSeverity.soon => AppColors.amber,
      FuelSeverity.sufficient => AppColors.success,
      FuelSeverity.unknown => AppColors.textFaint,
    };
    final stateColor = switch (structure.state) {
      'online' => AppColors.success,
      'shield_vulnerable' => AppColors.amber,
      'armor_reinforce' => AppColors.amber,
      'hull_reinforce' || 'hull_vulnerable' => AppColors.danger,
      _ => AppColors.textMuted,
    };
    final name = structure.name?.trim().isNotEmpty == true
        ? structure.name!
        : trf('建筑 #{0}', [structure.structureId]);
    final typeName = structure.typeName?.isNotEmpty == true
        ? structure.typeName!
        : trf('类型 #{0}', [structure.typeId]);
    final systemName = structure.systemName?.isNotEmpty == true
        ? structure.systemName!
        : trf('星系 #{0}', [structure.systemId]);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EveTypeIcon(
                  typeId: structure.typeId,
                  size: 40,
                  fallback: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.apartment_outlined,
                      color: AppColors.textMuted,
                      size: 19,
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
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Pill(
                            label: structureStateLabel(structure.state),
                            color: stateColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$typeName · $systemName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.local_gas_station_outlined,
                    size: 15,
                    color: fuelColor,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              fuel.title,
                              style: TextStyle(
                                color: fuelColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (structure.fuelExpires != null)
                            Text(
                              trf('到期：{0}', [
                                formatDateTime(structure.fuelExpires),
                              ]),
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 10.5,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fuel.detail,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ...[
              const SizedBox(height: 7),
              Row(
                children: [
                  if (structure.services.isNotEmpty)
                    Text(
                      trf('{0} 项服务', [structure.services.length]),
                      style: const TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 11,
                      ),
                    ),
                  const Spacer(),
                  Text(
                    trf('同步于 {0}', [formatRelative(structure.syncedAt)]),
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
