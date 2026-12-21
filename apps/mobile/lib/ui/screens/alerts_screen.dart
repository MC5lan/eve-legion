import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/alerts.dart';
import '../../core/utils/format.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';

/// Host-derived alerts for fuel and data sync failures.
///
/// Alerts are computed from the latest synchronized snapshots; they are not
/// push notifications and are refreshed on demand.
class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();
    final feedAsync = ref.watch(alertsProvider);

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            backgroundColor: AppColors.surfaceHigh,
            onRefresh: () async {
              ref.invalidate(alertsProvider);
              try {
                await ref.read(alertsProvider.future);
              } on Object {
                // The error state is rendered below.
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
                        '系统告警',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '刷新',
                      onPressed: () => ref.invalidate(alertsProvider),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                  child: Text(
                    '${workspace.ticker} · 主机根据最近同步的燃料和同步状态派生，不是推送通知。',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ),
                feedAsync.when(
                  data: (feed) {
                    if (feed.alerts.isEmpty) {
                      return GlassPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.verified_outlined,
                                  color: AppColors.success,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  '当前没有告警',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              '建筑燃料与当前同步状态没有需要你立即处理的问题。',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '数据生成于 ${formatRelative(feed.generatedAt)}',
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final critical = feed.alerts
                        .where((alert) => alert.severity == 'critical')
                        .length;
                    final other = feed.alerts.length - critical;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GlassPanel(
                          glowColor: critical > 0
                              ? AppColors.danger
                              : AppColors.amber,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                critical > 0
                                    ? Icons.warning_amber_rounded
                                    : Icons.notifications_active_outlined,
                                color: critical > 0
                                    ? AppColors.danger
                                    : AppColors.amber,
                                size: 21,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      critical > 0
                                          ? '$critical 条紧急告警'
                                          : '${feed.alerts.length} 条提醒',
                                      style: TextStyle(
                                        color: critical > 0
                                            ? AppColors.danger
                                            : AppColors.amber,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      other > 0 && critical > 0
                                          ? '另有 $other 条提醒需要查看。'
                                          : '告警来自主机最近一次同步快照。',
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11.5,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '生成于 ${formatRelative(feed.generatedAt)}',
                                      style: const TextStyle(
                                        color: AppColors.textFaint,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        const SectionLabel('ALERT FEED'),
                        const SizedBox(height: 8),
                        for (final alert in feed.alerts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _AlertCard(alert: alert),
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
                          '告警读取失败',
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
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => ref.invalidate(alertsProvider),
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

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert});

  final HostAlert alert;

  @override
  Widget build(BuildContext context) {
    final color = alert.severity == 'critical'
        ? AppColors.danger
        : AppColors.amber;
    final icon = switch (alert.kind) {
      'structure_fuel' => Icons.local_gas_station_outlined,
      'sync_error' => Icons.cloud_off_rounded,
      'authorization_missing' => Icons.key_off_outlined,
      _ => Icons.notifications_none_rounded,
    };
    final timestamp = alertTimestampLabel(alert);
    return GlassPanel(
      radius: 16,
      glowColor: color,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        alertTitle(alert),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(
                      label: alert.severity == 'critical' ? '紧急' : '提醒',
                      color: color,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  alertMessage(alert),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
                if (timestamp != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    timestamp,
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 10,
                    ),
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
