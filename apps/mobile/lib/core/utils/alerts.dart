import 'package:eve_client/eve_client.dart';

import 'format.dart';
import 'structure_status.dart';
import '../../l10n/l10n.dart';

/// User-facing title for a host-derived alert.
String alertTitle(HostAlert alert) {
  return switch (alert.kind) {
    'structure_fuel' => _fuelAlertTitle(alert),
    'sync_error' => trf('数据同步失败：{0}', [resourceLabel(alert.resource ?? '')]),
    'authorization_missing' => tr('尚未授权军团数据'),
    _ => tr('系统提醒'),
  };
}

/// User-facing detail for a host-derived alert.
String alertMessage(HostAlert alert) {
  switch (alert.kind) {
    case 'structure_fuel':
      final fuel = describeFuel(alert.fuelExpires);
      final name = alert.entityName?.trim().isNotEmpty == true
          ? alert.entityName!
          : trf('建筑 #{0}', [alert.entityId ?? '?']);
      final type = alert.typeName?.trim();
      final system = alert.systemName?.trim();
      final where = [
        if (type != null && type.isNotEmpty) type,
        if (system != null && system.isNotEmpty) system,
      ].join(' · ');
      return where.isEmpty
          ? '$name：${fuel.detail}'
          : '$name（$where）：${fuel.detail}';
    case 'sync_error':
      final message = alert.message?.trim();
      final label = resourceLabel(alert.resource ?? '');
      return message != null && message.isNotEmpty
          ? message
          : trf('主机同步{0}时失败，请管理员检查数据源。', [label]);
    case 'authorization_missing':
      return tr('管理员需要授权一个拥有军团数据权限的 EVE 角色，主机才能开始同步。');
    default:
      return alert.message?.trim().isNotEmpty == true
          ? alert.message!
          : tr('请查看主机当前状态。');
  }
}

/// Optional timestamp for the alert card footer.
String? alertTimestampLabel(HostAlert alert) {
  if (alert.kind == 'structure_fuel' && alert.fuelExpires != null) {
    return trf('燃料到期 {0}', [formatDateTime(alert.fuelExpires)]);
  }
  final occurred = alert.occurredAt;
  if (occurred != null) return trf('发生于 {0}', [formatRelative(occurred)]);
  return null;
}

String _fuelAlertTitle(HostAlert alert) {
  return switch (describeFuel(alert.fuelExpires).severity) {
    FuelSeverity.depleted => tr('建筑燃料已耗尽'),
    FuelSeverity.critical => tr('建筑燃料告急'),
    FuelSeverity.soon => tr('建筑燃料需要补充'),
    _ => tr('建筑燃料提醒'),
  };
}
