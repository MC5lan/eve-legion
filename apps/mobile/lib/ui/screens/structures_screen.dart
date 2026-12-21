import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/structure_status.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';
import '../workspace_actions.dart';

class StructuresScreen extends ConsumerWidget {
  const StructuresScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final workspace = session.workspace;
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('structures')) {
      return ModuleLocked(title: '建筑与燃料', roles: workspace.gameRoles);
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
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text(
                        '建筑与燃料',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (workspace.isAdmin)
                      TextButton.icon(
                        onPressed: session.busy
                            ? null
                            : () => syncWorkspaceNow(context, ref),
                        icon: const Icon(Icons.cloud_sync_outlined, size: 17),
                        label: const Text('同步'),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                  child: Text(
                    '${workspace.ticker} · 燃料到期时间来自主机最近的建筑同步。',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ),
                structuresAsync.when(
                  data: (structures) {
                    if (structures.isEmpty) {
                      return const GlassPanel(
                        child: Text(
                          '还没有同步到军团建筑。拥有 Station_Manager 或 Director 角色的数据源同步后，这里会显示建筑与燃料状态。',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                            height: 1.55,
                          ),
                        ),
                      );
                    }
                    final sorted = [...structures]
                      ..sort((a, b) {
                        final fa = a.fuelExpires;
                        final fb = b.fuelExpires;
                        if (fa == null && fb == null) return 0;
                        if (fa == null) return 1;
                        if (fb == null) return -1;
                        return fa.compareTo(fb);
                      });
                    var urgent = 0;
                    var soon = 0;
                    for (final structure in sorted) {
                      final severity = describeFuel(structure.fuelExpires)
                          .severity;
                      if (severity == FuelSeverity.depleted ||
                          severity == FuelSeverity.critical) {
                        urgent++;
                      } else if (severity == FuelSeverity.soon) {
                        soon++;
                      }
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _FuelSummary(
                          total: sorted.length,
                          urgent: urgent,
                          soon: soon,
                        ),
                        const SizedBox(height: 16),
                        const SectionLabel('STRUCTURES'),
                        const SizedBox(height: 8),
                        for (final structure in sorted)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _StructureCard(structure: structure),
                          ),
                      ],
                    );
                  },
                  loading: () => const GlassPanel(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(22),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  ),
                  error: (error, stack) => GlassPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '建筑数据读取失败',
                          style: TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          error is HostApiException
                              ? error.message
                              : '主机暂时没有响应。',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => ref.invalidate(structuresProvider),
                          child: const Text('重试'),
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
      title = '$urgent 座建筑燃料紧急或已耗尽';
      detail = '建议尽快安排补充燃料，避免建筑进入低功率状态。';
    } else if (soon > 0) {
      color = AppColors.amber;
      icon = Icons.schedule_rounded;
      title = '$soon 座建筑将在 7 天内耗尽燃料';
      detail = '建议近期安排补充燃料。';
    } else {
      color = AppColors.success;
      icon = Icons.verified_outlined;
      title = '全部建筑燃料充足';
      detail = '当前没有 7 天内需要补充燃料的建筑。';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          glowColor: color,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      detail,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _FuelMetric(label: '建筑总数', value: '$total'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FuelMetric(
                label: '燃料告急',
                value: '$urgent',
                color: urgent > 0 ? AppColors.danger : AppColors.success,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FuelMetric(
                label: '7 天内',
                value: '$soon',
                color: soon > 0 ? AppColors.amber : AppColors.success,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FuelMetric extends StatelessWidget {
  const _FuelMetric({
    required this.label,
    required this.value,
    this.color = AppColors.accent,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(12, 13, 10, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ],
      ),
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
        : '建筑 #${structure.structureId}';
    final typeName = structure.typeName?.isNotEmpty == true
        ? structure.typeName!
        : '类型 #${structure.typeId}';
    final systemName = structure.systemName?.isNotEmpty == true
        ? structure.systemName!
        : '星系 #${structure.systemId}';
    return GlassPanel(
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.apartment_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$typeName · $systemName',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Pill(
                label: structureStateLabel(structure.state),
                color: stateColor,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.local_gas_station_outlined,
                  size: 16,
                  color: fuelColor,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fuel.title,
                      style: TextStyle(
                        color: fuelColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      fuel.detail,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        height: 1.45,
                      ),
                    ),
                    if (structure.fuelExpires != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '到期：${formatDateTime(structure.fuelExpires)}',
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (structure.services.isNotEmpty)
                Pill(
                  label: '${structure.services.length} 项服务',
                  color: AppColors.textMuted,
                ),
              const Spacer(),
              Text(
                '同步于 ${formatRelative(structure.syncedAt)}',
                style: const TextStyle(
                  color: AppColors.textFaint,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
