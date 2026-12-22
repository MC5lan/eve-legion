import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../l10n/language_controller.dart';
import '../../state/session_controller.dart';
import '../widgets/ios_widgets.dart';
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
        backgroundColor: Colors.white,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 34,
                  ),
                  child: IntrinsicHeight(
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
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                services.isRemoteActive
                                    ? tr('SSH 远程主机')
                                    : tr('本机嵌入主机'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 132,
                              child: AppSegmented<AppLanguage>(
                                height: 32,
                                fontSize: 12.5,
                                selected: language,
                                onChanged: (value) => ref
                                    .read(appLanguageProvider.notifier)
                                    .setLanguage(value),
                                segments: const [
                                  AppSegment(
                                    value: AppLanguage.zh,
                                    label: '中文',
                                  ),
                                  AppSegment(
                                    value: AppLanguage.en,
                                    label: 'EN',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 34),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: const BrandMark(size: 70)
                              .animate(
                                onPlay: (controller) =>
                                    controller.repeat(reverse: true),
                              )
                              .moveY(
                                begin: 0,
                                end: -4,
                                duration: 2400.ms,
                                curve: Curves.easeInOut,
                              ),
                        ),
                        const SizedBox(height: 18),
                        Reveal(
                          index: 1,
                          offsetY: 0.08,
                          child: const Text(
                            'EVE Legion',
                            style: TextStyle(
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.3,
                              height: 1.05,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Reveal(
                          index: 2,
                          offsetY: 0.08,
                          child: Text(
                            tr('军团管理系统'),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Reveal(
                          index: 3,
                          offsetY: 0.08,
                          child: Text(
                            tr('把军团资产、成员与财务装进指挥舱。\n真实 ESI，本机优先，数据由你的游戏角色决定。'),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 15,
                              height: 1.55,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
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
                        Reveal(
                          index: 4,
                          offsetY: 0.06,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 54),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                ),
                                onPressed: session.busy || !configured
                                    ? null
                                    : () async {
                                        await HapticFeedback.selectionClick();
                                        await ref
                                            .read(
                                              sessionControllerProvider
                                                  .notifier,
                                            )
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
                                  session.busy
                                      ? tr('正在连接 EVE…')
                                      : tr('使用 EVE 账号登录'),
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 50),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const HostManagerScreen(),
                                  ),
                                ),
                                icon: const Icon(Icons.dns_outlined, size: 18),
                                label: Text(
                                  services.isRemoteActive
                                      ? trf('远程主机 · {0}', [
                                          services.activeHostLabel,
                                        ])
                                      : tr('当前本机主机 · 连接远程主机'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
                                      tr(
                                        '登录页由 EVE Online 官方提供，EVE Legion 不会接触你的密码',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppColors.textFaint,
                                        fontSize: 12,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(height: 18),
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
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'EVE Legion ${AppConfig.appVersion}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textFaint,
                            fontSize: 11.5,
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

class _ConfigHint extends StatelessWidget {
  const _ConfigHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFE2B0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 16, color: AppColors.amber),
              const SizedBox(width: 7),
              Text(
                tr('尚未配置 EVE 开发者应用'),
                style: const TextStyle(
                  color: Color(0xFF8A5200),
                  fontSize: 13,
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
              fontSize: 11.5,
              height: 1.5,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
