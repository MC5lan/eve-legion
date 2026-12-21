import 'package:intl/intl.dart';

String formatRelative(DateTime? value) {
  if (value == null) return '尚未';
  final local = value.toLocal();
  final now = DateTime.now();
  final diff = now.difference(local);
  if (diff.isNegative) return '刚刚';
  if (diff.inSeconds < 50) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return DateFormat('MM-dd HH:mm').format(local);
}

String formatDateTime(DateTime? value) {
  if (value == null) return '尚未同步';
  return DateFormat('MM-dd HH:mm').format(value.toLocal());
}

String formatIsk(String raw) {
  final value = double.tryParse(raw);
  if (value == null) return '$raw ISK';
  final absolute = value.abs();
  if (absolute >= 1e12) {
    return '${(value / 1e12).toStringAsFixed(2)}T ISK';
  }
  if (absolute >= 1e9) {
    return '${(value / 1e9).toStringAsFixed(2)}B ISK';
  }
  if (absolute >= 1e6) {
    return '${(value / 1e6).toStringAsFixed(2)}M ISK';
  }
  if (absolute >= 1e3) {
    return '${(value / 1e3).toStringAsFixed(1)}K ISK';
  }
  return '${NumberFormat('#,##0.00').format(value)} ISK';
}

String moduleLabel(String module) => switch (module) {
  'members' => '成员',
  'memberRoles' => '成员角色',
  'memberTitles' => '成员头衔',
  'titles' => '头衔定义',
  'divisions' => '分栏名称',
  'assets' => '资产',
  'wallets' => '钱包',
  'structures' => '建筑',
  _ => module,
};

const dataModuleOrder = <String>[
  'members',
  'memberRoles',
  'memberTitles',
  'titles',
  'divisions',
  'assets',
  'wallets',
  'structures',
];

String moduleRequirement(String module) => switch (module) {
  'members' => '任意军团成员',
  'memberRoles' => 'Personnel_Manager 或 Director',
  'memberTitles' => 'Director',
  'titles' => 'Director',
  'divisions' => 'Director',
  'assets' => 'Director',
  'wallets' => 'Accountant / Junior_Accountant',
  'structures' => 'Station_Manager',
  _ => '游戏角色',
};

String resourceLabel(String resource) => switch (resource) {
  'members' => '成员',
  'member_roles' => '成员角色',
  'member_titles' => '成员头衔',
  'titles' => '头衔定义',
  'divisions' => '分栏名称',
  'assets' => '资产',
  'prices' => '市场估值',
  'wallet_balances' => '钱包余额',
  'wallet_journal' => '钱包流水',
  'wallet_transactions' => '钱包交易',
  'structures' => '建筑',
  _ => resource,
};

String syncStatusLabel(String? status) => switch (status) {
  'synced' => '已同步',
  'not_modified' => '无变化',
  'skipped' => '未到时间',
  'error' => '失败',
  null => '未同步',
  _ => status,
};

String eventLabel(String event) => switch (event) {
  'joined' => '加入军团',
  'left' => '离开军团',
  'added' => '资产出现',
  'removed' => '资产消失',
  'changed' => '资产变更',
  _ => event,
};

String locationFlagLabel(String flag) {
  final corpHangar = RegExp(r'^CorpSAG(\d+)$').firstMatch(flag);
  if (corpHangar != null) return '军团机库分栏 ${corpHangar.group(1)}';
  return switch (flag) {
    'Hangar' => '机库',
    'Cargo' => '货舱',
    'Deliveries' => '投递',
    'CorpDeliveries' => '军团投递',
    'AssetSafety' => '资产安全',
    'ShipHangar' => '舰船机库',
    'FleetHangar' => '舰队机库',
    'Unlocked' => '未锁定',
    'Wardrobe' => '衣柜',
    _ => flag,
  };
}

String walletRefTypeLabel(String refType) => switch (refType) {
  'market_transaction' => '市场交易',
  'market_escrow' => '市场托管',
  'broker_fee' => '经纪人费用',
  'transaction_tax' => '交易税',
  'bounty_prizes' => '赏金',
  'bounty_prize_corporate' => '军团赏金',
  'corporate_reward_payout' => '军团奖励',
  'industry_job_tax' => '工业税',
  'manufacturing' => '制造',
  'research' => '科研',
  'reprocessing_tax' => '精炼税',
  'planetary_import_tax' => '行星进口税',
  'planetary_export_tax' => '行星出口税',
  'clone_activation' => '克隆激活',
  'jump_clone_activation_fee' => '跳跃克隆费用',
  'insurance' => '保险',
  'contract_price' => '合同收入',
  'contract_price_payment_corp' => '合同付款',
  'contract_brokers_fee' => '合同经纪人费用',
  'contract_sales_tax' => '合同交易税',
  _ => refType,
};
