import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../widgets/module_locked.dart';
import '../screens/wallet_ledger_screen.dart';
import '../screens/wallet_transactions_screen.dart';
import '../widgets/space_backdrop.dart';
import '../../l10n/l10n.dart';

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
    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: AppColors.surfaceHigh,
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
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          Text(tr('军团钱包'), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 2),
          Text(
            tr(
              '余额、最近 30 天流水与市场交易来自 EVE 军团钱包分栏，只有拥有 Accountant / Junior Accountant 游戏角色的成员可见。',
            ),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WalletLedgerScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: Text(tr('钱包流水')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WalletTransactionsScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.sell_outlined, size: 17),
                  label: Text(tr('市场交易')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          walletsAsync.when(
            data: (wallets) {
              if (wallets.isEmpty) {
                return GlassPanel(
                  child: Text(
                    tr('还没有同步到钱包余额。授权军团数据并等待主机同步后，这里会出现分栏余额。'),
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.55,
                    ),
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
                  GlassPanel(
                    glowColor: AppColors.amber,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.account_balance_wallet_rounded,
                              color: AppColors.amber,
                              size: 19,
                            ),
                            SizedBox(width: 8),
                            Text(
                              tr('军团钱包余额合计'),
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          formatIsk(total.toString()),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          trf('最近同步 {0}', [formatRelative(latest)]),
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  GlassPanel(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < wallets.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _WalletRow(
                            wallet: wallets[i],
                            name: walletNames[wallets[i].division],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
            loading: () => const GlassPanel(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
            error: (error, stack) => GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('钱包数据读取失败'),
                    style: TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error is HostApiException ? error.message : tr('主机暂时没有响应。'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.invalidate(walletsProvider),
                    child: Text(tr('重试')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletRow extends StatelessWidget {
  const _WalletRow({required this.wallet, this.name});

  final HostWallet wallet;
  final String? name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${wallet.division}',
              style: const TextStyle(
                color: AppColors.amber,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name ?? trf('钱包分栏 {0}', [wallet.division]),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  trf('同步于 {0}', [formatRelative(wallet.syncedAt)]),
                  style: const TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatIsk(wallet.balance),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
