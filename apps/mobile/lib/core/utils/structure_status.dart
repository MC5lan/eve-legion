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
    return const FuelStatus(
      severity: FuelSeverity.unknown,
      title: '燃料数据不可用',
      detail: '主机没有返回燃料到期时间。',
    );
  }
  final current = (now ?? DateTime.now()).toUtc();
  final remaining = fuelExpires.toUtc().difference(current);
  if (remaining <= Duration.zero) {
    return const FuelStatus(
      severity: FuelSeverity.depleted,
      title: '燃料已耗尽',
      detail: '燃料到期时间已经过去，建筑即将或已经进入低功率状态。',
    );
  }
  final remainingText = _durationLabel(remaining);
  if (remaining < const Duration(hours: 24)) {
    return FuelStatus(
      severity: FuelSeverity.critical,
      title: '燃料紧急',
      detail: '约 $remainingText 后耗尽，建议今天补充燃料。',
    );
  }
  if (remaining < const Duration(days: 7)) {
    return FuelStatus(
      severity: FuelSeverity.soon,
      title: '需要补充燃料',
      detail: '约 $remainingText 后耗尽。',
    );
  }
  return FuelStatus(
    severity: FuelSeverity.sufficient,
    title: '燃料充足',
    detail: '约 $remainingText 后耗尽。',
  );
}

String structureStateLabel(String state) => switch (state) {
  'online' => '在线',
  'shield_vulnerable' => '护盾脆弱',
  'armor_reinforce' => '装甲增强',
  'hull_reinforce' => '结构增强',
  'hull_vulnerable' => '结构脆弱',
  'anchor_vulnerable' => '锚定脆弱',
  'anchoring' => '锚定中',
  'unanchoring' => '解除锚定',
  _ => state,
};

String _durationLabel(Duration duration) {
  if (duration.inDays >= 1) {
    return '${duration.inDays} 天';
  }
  if (duration.inHours >= 1) {
    return '${duration.inHours} 小时';
  }
  if (duration.inMinutes >= 1) {
    return '${duration.inMinutes} 分钟';
  }
  return '不到 1 分钟';
}
