import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../l10n/language_controller.dart';
import '../../state/session_controller.dart';
import '../widgets/space_backdrop.dart';
import 'host_manager_screen.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(appServicesProvider);
    final session = ref.watch(sessionControllerProvider);
    final configured = services.config.hasEveClientId;
    final language = ref.watch(appLanguageProvider);

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 38,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              services.isRemoteActive
                                  ? tr('SSH 远程主机')
                                  : tr('本机嵌入主机'),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                            const Spacer(),
                            _MiniLanguageToggle(
                              language: language,
                              onSelect: (value) => ref
                                  .read(appLanguageProvider.notifier)
                                  .setLanguage(value),
                            ),
                          ],
                        ),
                        const SizedBox(height: 40),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: BrandMark(size: 56),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'EVE Legion',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('军团管理系统'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          tr('把军团资产、成员与财务装进指挥舱。\n真实 ESI，本机优先，数据由你的游戏角色决定。'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (session.error != null) ...[
                          SessionErrorBanner(
                            message: session.error!,
                            onDismiss: () => ref
                                .read(sessionControllerProvider.notifier)
                                .clearError(),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (!configured) ...[
                          const _ConfigHint(),
                          const SizedBox(height: 12),
                        ],
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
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
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.login_rounded, size: 19),
                          label: Text(
                            session.busy ? tr('正在连接 EVE…') : tr('使用 EVE 账号登录'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const HostManagerScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.dns_outlined, size: 18),
                          label: Text(
                            services.isRemoteActive
                                ? trf('远程主机 · {0}', [services.activeHostLabel])
                                : tr('当前本机主机 · 连接远程主机'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.lock_outline_rounded,
                              size: 13,
                              color: AppColors.textFaint,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                tr('登录页由 EVE Online 官方提供，EVE Legion 不会接触你的密码'),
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
                        const Spacer(),
                        const SizedBox(height: 24),
                        Text(
                          services.isRemoteActive
                              ? trf('远程主机 {0} · SSH {1}@{2}', [
                                  services.activeHostLabel,
                                  services.activeRemoteProfile?.username,
                                  services.activeRemoteProfile?.host,
                                ])
                              : trf('本机主机 {0}:{1}', [
                                  services.localHostInfo.baseUri.host,
                                  services.localHostInfo.port,
                                ]),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'EVE Legion ${AppConfig.appVersion}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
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

class _MiniLanguageToggle extends StatelessWidget {
  const _MiniLanguageToggle({required this.language, required this.onSelect});

  final AppLanguage language;
  final ValueChanged<AppLanguage> onSelect;

  @override
  Widget build(BuildContext context) {
    Widget item(String label, AppLanguage value) {
      final selected = language == value;
      return InkWell(
        onTap: () => onSelect(value),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.accent : AppColors.textFaint,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        item('中文', AppLanguage.zh),
        const Text('|', style: TextStyle(color: AppColors.line, fontSize: 11)),
        item('EN', AppLanguage.en),
      ],
    );
  }
}

class _ConfigHint extends StatelessWidget {
  const _ConfigHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 15, color: AppColors.amber),
              const SizedBox(width: 7),
              Text(
                tr('尚未配置 EVE 开发者应用'),
                style: const TextStyle(
                  color: AppColors.amber,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          SelectableText(
            tr(
              '构建时加入 --dart-define=EVE_CLIENT_ID=<你的 client id>。\n同时在 EVE 开发者后台登记回调：eveauthlegion://sso/callback',
            ),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.5,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
