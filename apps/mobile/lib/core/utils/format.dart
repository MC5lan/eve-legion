import 'package:intl/intl.dart';

import '../../l10n/l10n.dart';

String formatRelative(DateTime? value) {
  if (value == null) return tr('尚未');
  final local = value.toLocal();
  final now = DateTime.now();
  final diff = now.difference(local);
  if (diff.isNegative) return tr('刚刚');
  if (diff.inSeconds < 50) return tr('刚刚');
  if (diff.inMinutes < 60) return trf('{0} 分钟前', [diff.inMinutes]);
  if (diff.inHours < 24) return trf('{0} 小时前', [diff.inHours]);
  if (diff.inDays < 7) return trf('{0} 天前', [diff.inDays]);
  return DateFormat('MM-dd HH:mm').format(local);
}

String formatDateTime(DateTime? value) {
  if (value == null) return tr('尚未同步');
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
  'members' => tr('成员'),
  'memberRoles' => tr('成员角色'),
  'memberTitles' => tr('成员头衔'),
  'titles' => tr('头衔定义'),
  'divisions' => tr('分栏名称'),
  'assets' => tr('资产'),
  'wallets' => tr('钱包'),
  'structures' => tr('建筑'),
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
  'members' => tr('任意军团成员'),
  'memberRoles' => tr('Personnel_Manager 或 Director'),
  'memberTitles' => 'Director',
  'titles' => 'Director',
  'divisions' => 'Director',
  'assets' => 'Director',
  'wallets' => 'Accountant / Junior_Accountant',
  'structures' => 'Station_Manager',
  _ => tr('游戏角色'),
};

String resourceLabel(String resource) => switch (resource) {
  'members' => tr('成员'),
  'member_roles' => tr('成员角色'),
  'member_titles' => tr('成员头衔'),
  'titles' => tr('头衔定义'),
  'divisions' => tr('分栏名称'),
  'assets' => tr('资产'),
  'prices' => tr('市场估值'),
  'wallet_balances' => tr('钱包余额'),
  'wallet_journal' => tr('钱包流水'),
  'wallet_transactions' => tr('钱包交易'),
  'structures' => tr('建筑'),
  _ => resource,
};

String syncStatusLabel(String? status) => switch (status) {
  'synced' => tr('已同步'),
  'not_modified' => tr('无变化'),
  'skipped' => tr('未到时间'),
  'error' => tr('失败'),
  null => tr('未同步'),
  _ => status,
};

String eventLabel(String event) => switch (event) {
  'joined' => tr('加入军团'),
  'left' => tr('离开军团'),
  'added' => tr('资产出现'),
  'removed' => tr('资产消失'),
  'changed' => tr('资产变更'),
  _ => event,
};

String locationFlagLabel(String flag) {
  final corpHangar = RegExp(r'^CorpSAG(\d+)$').firstMatch(flag);
  if (corpHangar != null) return trf('军团机库分栏 {0}', [corpHangar.group(1)]);
  return switch (flag) {
    'Hangar' => tr('机库'),
    'Cargo' => tr('货舱'),
    'Deliveries' => tr('投递'),
    'CorpDeliveries' => tr('军团投递'),
    'AssetSafety' => tr('资产安全'),
    'ShipHangar' => tr('舰船机库'),
    'FleetHangar' => tr('舰队机库'),
    'Unlocked' => tr('未锁定'),
    'Wardrobe' => tr('衣柜'),
    _ => flag,
  };
}

String walletRefTypeLabel(String refType) => switch (refType) {
  'market_transaction' => tr('市场交易'),
  'market_escrow' => tr('市场托管'),
  'broker_fee' => tr('经纪人费用'),
  'transaction_tax' => tr('交易税'),
  'bounty_prizes' => tr('赏金'),
  'bounty_prize_corporate' => tr('军团赏金'),
  'corporate_reward_payout' => tr('军团奖励'),
  'industry_job_tax' => tr('工业税'),
  'manufacturing' => tr('制造'),
  'research' => tr('科研'),
  'reprocessing_tax' => tr('精炼税'),
  'planetary_import_tax' => tr('行星进口税'),
  'planetary_export_tax' => tr('行星出口税'),
  'clone_activation' => tr('克隆激活'),
  'jump_clone_activation_fee' => tr('跳跃克隆费用'),
  'insurance' => tr('保险'),
  'contract_price' => tr('合同收入'),
  'contract_price_payment_corp' => tr('合同付款'),
  'contract_brokers_fee' => tr('合同经纪人费用'),
  'contract_sales_tax' => tr('合同交易税'),
  _ => refType,
};
