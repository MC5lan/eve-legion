import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import 'host_manager_screen.dart';
import '../widgets/space_backdrop.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(appServicesProvider);
    final session = ref.watch(sessionControllerProvider);
    final configured = services.config.hasEveClientId;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 48,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SectionLabel(
                            services.isRemoteActive
                                ? 'REMOTE HOST · SSH'
                                : 'LOCAL HOST · READY',
                          ),
                          const Spacer(),
                          Text(
                            'v${AppConfig.appVersion}',
                            style: const TextStyle(
                              color: AppColors.textFaint,
                              fontSize: 11,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 46),
                      const Align(
                            alignment: Alignment.centerLeft,
                            child: BrandMark(),
                          )
                          .animate()
                          .fadeIn(duration: 650.ms)
                          .scale(
                            begin: const Offset(0.88, 0.88),
                            curve: Curves.easeOutBack,
                          ),
                      const SizedBox(height: 28),
                      const Text(
                        'EVE',
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 46,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 10,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                            '军团管理系统',
                            style: TextStyle(
                              fontSize: 29,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              height: 1.2,
                            ),
                          )
                          .animate(delay: 100.ms)
                          .fadeIn(duration: 500.ms)
                          .slideY(begin: 0.1, curve: Curves.easeOutCubic),
                      const SizedBox(height: 14),
                      const Text(
                        '把军团资产、成员与财务装进指挥舱。\n真实 ESI，本机优先，数据由你的游戏角色决定。',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                          height: 1.65,
                        ),
                      ).animate(delay: 160.ms).fadeIn(duration: 500.ms),
                      const SizedBox(height: 28),
                      const GlassPanel(
                            padding: EdgeInsets.fromLTRB(16, 6, 16, 6),
                            child: Column(
                              children: [
                                _FeatureRow(
                                  icon: Icons.inventory_2_outlined,
                                  title: '资产与库存快照',
                                  body: '分页缓存、ETag 校验、变化追踪',
                                ),
                                Divider(height: 1),
                                _FeatureRow(
                                  icon: Icons.shield_outlined,
                                  title: '游戏角色决定可见范围',
                                  body: 'Director、Accountant、Station Manager 自动生效',
                                ),
                                Divider(height: 1),
                                _FeatureRow(
                                  icon: Icons.hub_outlined,
                                  title: '本地或 SSH 主机',
                                  body: '同一套内核，管理团队可共享同一军团数据',
                                ),
                              ],
                            ),
                          )
                          .animate(delay: 220.ms)
                          .fadeIn(duration: 500.ms)
                          .slideY(begin: 0.06, curve: Curves.easeOutCubic),
                      const SizedBox(height: 22),
                      if (session.error != null) ...[
                        SessionErrorBanner(
                          message: session.error!,
                          onDismiss: () => ref
                              .read(sessionControllerProvider.notifier)
                              .clearError(),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (!configured) ...[
                        const _ConfigHint(),
                        const SizedBox(height: 14),
                      ],
                      FilledButton.icon(
                        onPressed: session.busy || !configured
                            ? null
                            : () async {
                                await HapticFeedback.selectionClick();
                                await ref
                                    .read(sessionControllerProvider.notifier)
                                    .loginWithEve();
                              },
                        icon: session.busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.login_rounded),
                        label: Text(session.busy ? '正在连接 EVE…' : '使用 EVE 账号登录'),
                      ).animate(delay: 300.ms).fadeIn(duration: 400.ms),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: AppColors.textFaint,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '登录页由 EVE Online 官方提供，EVE Legion 不会接触你的密码',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textFaint,
                                fontSize: 11,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const HostManagerScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.dns_outlined, size: 16),
                        label: Text(
                          services.isRemoteActive
                              ? '远程主机 · ${services.activeHostLabel}'
                              : '当前本机主机 · 连接远程主机',
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        services.isRemoteActive
                            ? '远程主机 ${services.activeHostLabel} · SSH ${services.activeRemoteProfile?.username}@${services.activeRemoteProfile?.host}'
                            : '本机主机 ${services.localHostInfo.baseUri.host}:${services.localHostInfo.port}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 10,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.accent, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.4,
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

class _ConfigHint extends StatelessWidget {
  const _ConfigHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.28)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.key_rounded, size: 16, color: AppColors.amber),
              SizedBox(width: 8),
              Text(
                '尚未配置 EVE 开发者应用',
                style: TextStyle(
                  color: AppColors.amber,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          SelectableText(
            '构建时加入 --dart-define=EVE_CLIENT_ID=<你的 client id>。\n'
            '同时在 EVE 开发者后台登记回调：eveauthlegion://sso/callback',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              height: 1.55,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
