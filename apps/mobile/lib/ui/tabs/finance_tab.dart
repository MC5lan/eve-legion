import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../l10n/l10n.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../desktop/desktop_pages.dart';
import '../screens/wallet_ledger_screen.dart';
import '../screens/wallet_transactions_screen.dart';
import '../widgets/atoms.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/module_locked.dart';
import '../widgets/space_backdrop.dart';

/// Wallet overview: total balance, entries to journal/transactions and a
/// compact grid of every wallet division, all on one screen without scrolling.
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
    if (AppLayout.isDesktop(context)) {
      return const DesktopFinanceTab();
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
      child: FixedTabBody(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Reveal(
              index: 0,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('军团钱包'),
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 1),
            Reveal(
              index: 1,
              child: Text(
                tr(
                  '余额、最近 30 天流水与市场交易来自 EVE 军团钱包分栏，只有拥有 Accountant / Junior Accountant 游戏角色的成员可见。',
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 10),
            walletsAsync.when(
              loading: () => const Column(
                children: [
                  SkeletonBox(height: 104, radius: 24),
                  SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: SkeletonBox(height: 48, radius: 16)),
                      SizedBox(width: 10),
                      Expanded(child: SkeletonBox(height: 48, radius: 16)),
                    ],
                  ),
                  SizedBox(height: 10),
                  SkeletonBox(height: 190, radius: 20),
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
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Reveal(
                      index: 2,
                      child: _WalletHero(total: total, latest: latest),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 3,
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
                                  builder: (_) =>
                                      const WalletTransactionsScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Reveal(
                      index: 4,
                      child: Row(
                        children: [
                          Text(
                            tr('钱包分栏'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            trf('{0} 个分栏', [wallets.length]),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    Reveal(
                      index: 5,
                      child: _DivisionsGrid(
                        wallets: wallets,
                        names: walletNames,
                        total: total,
                      ),
                    ),
                  ],
                );
              },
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
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: -54,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Positioned(
            right: 46,
            bottom: -86,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.amber.withValues(alpha: 0.16),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 14, 17, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 25,
                      height: 25,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      tr('军团钱包余额合计'),
                      style: const TextStyle(
                        color: Color(0xFFD1D1D6),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedNumber(
                  value: total,
                  format: (value) => formatIsk(value.toString()),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 31,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  trf('最近同步 {0}', [formatRelative(latest)]),
                  style: const TextStyle(
                    color: Color(0xFFA1A1A6),
                    fontSize: 11.5,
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
        padding: const EdgeInsets.fromLTRB(11, 8, 7, 8),
        radius: 16,
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 30, radius: 9),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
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

class _DivisionsGrid extends StatelessWidget {
  const _DivisionsGrid({
    required this.wallets,
    required this.names,
    required this.total,
  });

  final List<HostWallet> wallets;
  final Map<int, String> names;
  final double total;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final itemWidth = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final wallet in wallets)
              SizedBox(
                width: itemWidth,
                height: 46,
                child: _DivisionTile(
                  wallet: wallet,
                  name: names[wallet.division],
                  total: total,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DivisionTile extends StatelessWidget {
  const _DivisionTile({
    required this.wallet,
    required this.name,
    required this.total,
  });

  final HostWallet wallet;
  final String? name;
  final double total;

  @override
  Widget build(BuildContext context) {
    final share = total.abs() <= 0
        ? 0.0
        : ((double.tryParse(wallet.balance) ?? 0) / total).clamp(0.0, 1.0);
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(9, 0, 8, 0),
      radius: 14,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share.toDouble()),
              duration: const Duration(milliseconds: 850),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value,
                child: Container(
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${wallet.division}',
                  style: const TextStyle(
                    color: AppColors.amber,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name ?? trf('钱包分栏 {0}', [wallet.division]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      formatIsk(wallet.balance),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
