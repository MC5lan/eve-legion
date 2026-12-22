import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../screens/wallet_ledger_screen.dart';
import '../screens/wallet_transactions_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';

class FinanceTab extends ConsumerWidget {
  const FinanceTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const SizedBox.shrink();
    if (!workspace.canView('wallets')) {
      return ModuleLocked(title: tr('财务'), roles: workspace.gameRoles);
    }

    final walletsAsync = ref.watch(walletsProvider);
    final divisions =
        ref.watch(divisionsProvider).asData?.value ?? const <HostDivision>[];
    final walletNames = {
      for (final division in divisions)
        if (division.kind == 'wallet' && division.name.trim().isNotEmpty)
          division.division: division.name,
    };

    return SpaceBackdrop(
      child: RefreshIndicator(
        color: AppColors.accent,
        backgroundColor: Colors.white,
        onRefresh: () async {
          ref.invalidate(walletsProvider);
          ref.invalidate(divisionsProvider);
          try {
            await ref.read(walletsProvider.future);
          } on Object {
            // Error state is rendered below.
          }
        },
        child: ListView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
          children: [
            Reveal(
              index: 0,
              child: Text(
                tr('军团钱包'),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
            ),
            const SizedBox(height: 1),
            Reveal(
              index: 1,
              child: Text(
                tr(
                  '余额、最近 30 天流水与市场交易来自 EVE 军团钱包分栏，只有拥有 Accountant / Junior Accountant 游戏角色的成员可见。',
                ),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Reveal(
              index: 2,
              child: Row(
                children: [
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.receipt_long_outlined,
                      color: AppColors.accent,
                      title: tr('钱包流水'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const WalletLedgerScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.sell_outlined,
                      color: AppColors.secondary,
                      title: tr('市场交易'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const WalletTransactionsScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            walletsAsync.when(
              data: (wallets) {
                if (wallets.isEmpty) {
                  return GlassPanel(
                    child: EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      title: tr('还没有同步到钱包余额。授权军团数据并等待主机同步后，这里会出现分栏余额。'),
                    ),
                  );
                }
                var total = 0.0;
                for (final wallet in wallets) {
                  total += double.tryParse(wallet.balance) ?? 0;
                }
                final latest = wallets
                    .map((wallet) => wallet.syncedAt)
                    .reduce((a, b) => a.isAfter(b) ? a : b);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Reveal(
                      index: 3,
                      child: _WalletHero(total: total, latest: latest),
                    ),
                    const SizedBox(height: 14),
                    Reveal(
                      index: 4,
                      child: SectionTitle(
                        tr('钱包分栏'),
                        subtitle: trf('{0} 个分栏', [wallets.length]),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Reveal(
                      index: 5,
                      child: GlassPanel(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
                        child: Column(
                          children: [
                            for (var i = 0; i < wallets.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _WalletRow(
                                wallet: wallets[i],
                                name: walletNames[wallets[i].division],
                                total: total,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Column(
                children: [
                  SkeletonBox(width: double.infinity, height: 136, radius: 28),
                  SizedBox(height: 14),
                  ListSkeleton(rows: 4, rowHeight: 64),
                ],
              ),
              error: (error, stack) => GlassPanel(
                child: EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: tr('钱包数据读取失败'),
                  message: error is HostApiException
                      ? error.message
                      : tr('主机暂时没有响应。'),
                  action: TextButton(
                    onPressed: () => ref.invalidate(walletsProvider),
                    child: Text(tr('重试')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        radius: 18,
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 34, radius: 11),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.15,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletHero extends StatelessWidget {
  const _WalletHero({required this.total, required this.latest});

  final double total;
  final DateTime latest;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C1C1E), Color(0xFF0A0A0B)],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -36,
            top: -56,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Positioned(
            right: 50,
            bottom: -86,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.amber.withValues(alpha: 0.16),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tr('军团钱包余额合计'),
                      style: const TextStyle(
                        color: Color(0xFFD1D1D6),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AnimatedNumber(
                  value: total,
                  format: (value) => formatIsk(value.toString()),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.9,
                    height: 1.12,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  trf('最近同步 {0}', [formatRelative(latest)]),
                  style: const TextStyle(
                    color: Color(0xFFA1A1A6),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletRow extends StatelessWidget {
  const _WalletRow({required this.wallet, required this.total, this.name});

  final HostWallet wallet;
  final double total;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final balance = double.tryParse(wallet.balance) ?? 0;
    final share = total.abs() <= 0 ? 0.0 : (balance / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.11),
              shape: BoxShape.circle,
            ),
            child: Text(
              '${wallet.division}',
              style: const TextStyle(
                color: AppColors.amber,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name ?? trf('钱包分栏 {0}', [wallet.division]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        trf('同步于 {0}', [formatRelative(wallet.syncedAt)]),
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: share.toDouble()),
                        duration: const Duration(milliseconds: 800),
                        curve: Curves.easeOutCubic,
                        builder: (context, animated, _) => SizedBox(
                          width: 64,
                          child: LinearProgressIndicator(
                            value: animated,
                            minHeight: 4,
                            backgroundColor: AppColors.surfaceHigh,
                            color: AppColors.amber,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            formatIsk(wallet.balance),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
