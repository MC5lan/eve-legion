import '../../l10n/l10n.dart';

enum FuelSeverity { unknown, sufficient, soon, critical, depleted }

class FuelStatus {
  const FuelStatus({
    required this.severity,
    required this.title,
    required this.detail,
  });

  final FuelSeverity severity;
  final String title;
  final String detail;
}

FuelStatus describeFuel(DateTime? fuelExpires, {DateTime? now}) {
  if (fuelExpires == null) {
    return FuelStatus(
      severity: FuelSeverity.unknown,
      title: tr('燃料数据不可用'),
      detail: tr('主机没有返回燃料到期时间。'),
    );
  }
  final current = (now ?? DateTime.now()).toUtc();
  final remaining = fuelExpires.toUtc().difference(current);
  if (remaining <= Duration.zero) {
    return FuelStatus(
      severity: FuelSeverity.depleted,
      title: tr('燃料已耗尽'),
      detail: tr('燃料到期时间已经过去，建筑即将或已经进入低功率状态。'),
    );
  }
  final remainingText = _durationLabel(remaining);
  if (remaining < const Duration(hours: 24)) {
    return FuelStatus(
      severity: FuelSeverity.critical,
      title: tr('燃料紧急'),
      detail: trf('约 {0} 后耗尽，建议今天补充燃料。', [remainingText]),
    );
  }
  if (remaining < const Duration(days: 7)) {
    return FuelStatus(
      severity: FuelSeverity.soon,
      title: tr('需要补充燃料'),
      detail: trf('约 {0} 后耗尽。', [remainingText]),
    );
  }
  return FuelStatus(
    severity: FuelSeverity.sufficient,
    title: tr('燃料充足'),
    detail: trf('约 {0} 后耗尽。', [remainingText]),
  );
}

String structureStateLabel(String state) => switch (state) {
  'online' => tr('在线'),
  'shield_vulnerable' => tr('护盾脆弱'),
  'armor_reinforce' => tr('装甲增强'),
  'hull_reinforce' => tr('结构增强'),
  'hull_vulnerable' => tr('结构脆弱'),
  'anchor_vulnerable' => tr('锚定脆弱'),
  'anchoring' => tr('锚定中'),
  'unanchoring' => tr('解除锚定'),
  _ => state,
};

String _durationLabel(Duration duration) {
  if (duration.inDays >= 1) {
    return trf('{0} 天', [duration.inDays]);
  }
  if (duration.inHours >= 1) {
    return trf('{0} 小时', [duration.inHours]);
  }
  if (duration.inMinutes >= 1) {
    return trf('{0} 分钟', [duration.inMinutes]);
  }
  return tr('不到 1 分钟');
}
