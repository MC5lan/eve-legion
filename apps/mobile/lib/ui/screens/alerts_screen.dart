import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/alerts.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';

/// Host-derived alerts for fuel and data sync failures.
///
/// Alerts are computed from the latest synchronized snapshots; they are not
/// push notifications and are refreshed on demand.
class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  int _filter = 0; // 0 all, 1 critical, 2 warning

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
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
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
                        tr('系统告警'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: tr('刷新'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => ref.invalidate(alertsProvider),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  trf('{0} · 主机根据最近同步的燃料和同步状态派生，不是推送通知。', [workspace.ticker]),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                feedAsync.when(
                  data: (feed) {
                    if (feed.alerts.isEmpty) {
                      return EmptyState(
                        icon: Icons.verified_outlined,
                        title: tr('当前没有告警'),
                        message: tr('建筑燃料与当前同步状态没有需要你立即处理的问题。'),
                      );
                    }
                    final critical = feed.alerts
                        .where((alert) => alert.severity == 'critical')
                        .length;
                    final other = feed.alerts.length - critical;
                    final query = _query.trim().toLowerCase();
                    final filtered = [
                      for (final alert in feed.alerts)
                        if ((_filter == 0 ||
                                (_filter == 1 &&
                                    alert.severity == 'critical') ||
                                (_filter == 2 &&
                                    alert.severity != 'critical')) &&
                            _matches(alert, query))
                          alert,
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GlassPanel(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                critical > 0
                                    ? Icons.warning_amber_rounded
                                    : Icons.notifications_none_rounded,
                                color: critical > 0
                                    ? AppColors.danger
                                    : AppColors.amber,
                                size: 20,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      critical > 0
                                          ? trf('{0} 条紧急告警', [critical])
                                          : trf('{0} 条提醒', [
                                              feed.alerts.length,
                                            ]),
                                      style: TextStyle(
                                        color: critical > 0
                                            ? AppColors.danger
                                            : AppColors.amber,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      other > 0 && critical > 0
                                          ? trf('另有 {0} 条提醒需要查看。', [other])
                                          : tr('告警来自主机最近一次同步快照。'),
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11.5,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      trf('生成于 {0}', [
                                        formatRelative(feed.generatedAt),
                                      ]),
                                      style: const TextStyle(
                                        color: AppColors.textFaint,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppSearchField(
                          controller: _searchController,
                          hintText: tr('搜索告警'),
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
                              label: tr('紧急'),
                              selected: _filter == 1,
                              onTap: () => setState(() => _filter = 1),
                            ),
                            const SizedBox(width: 8),
                            FilterPill(
                              label: tr('提醒'),
                              selected: _filter == 2,
                              onTap: () => setState(() => _filter = 2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (filtered.isEmpty)
                          EmptyState(
                            icon: Icons.search_off_rounded,
                            title: tr('没有匹配的告警'),
                          )
                        else
                          for (final alert in filtered)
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
                  error: (error, stack) => EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: tr('告警读取失败'),
                    message: error is HostApiException
                        ? error.message
                        : tr('主机暂时没有响应。'),
                    action: TextButton(
                      onPressed: () => ref.invalidate(alertsProvider),
                      child: Text(tr('重试')),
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

  bool _matches(HostAlert alert, String query) {
    if (query.isEmpty) return true;
    final fields = [
      alertTitle(alert),
      alertMessage(alert),
      alertTimestampLabel(alert) ?? '',
      alert.kind,
      alert.module ?? '',
      alert.entityName ?? '',
      alert.typeName ?? '',
      alert.systemName ?? '',
    ];
    return fields.any((field) => field.toLowerCase().contains(query));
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
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          const SizedBox(width: 10),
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
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(
                      label: alert.severity == 'critical' ? tr('紧急') : tr('提醒'),
                      color: color,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  alertMessage(alert),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
                if (timestamp != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    timestamp,
                    style: const TextStyle(
                      color: AppColors.textFaint,
                      fontSize: 11,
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
