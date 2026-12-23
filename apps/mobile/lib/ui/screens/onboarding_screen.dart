import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/eve_image.dart';
import '../widgets/space_backdrop.dart';
import '../../l10n/l10n.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _inviteController = TextEditingController();

  @override
  void dispose() {
    _inviteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sessionControllerProvider);
    final profile = state.profile;
    String? characterName;
    if (profile != null) {
      for (final character in profile.characters) {
        if (character.characterId == profile.activeCharacterId) {
          characterName = character.name;
          break;
        }
      }
      characterName ??= profile.characters.isEmpty
          ? null
          : profile.characters.first.name;
    }

    return SpaceBackdrop(
      desktopMaxWidth: 640,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            children: [
              Row(
                children: [
                  if (profile != null &&
                      profile.activeCharacterId.isNotEmpty) ...[
                    EvePortrait(
                      characterId: profile.activeCharacterId,
                      size: 40,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('EVE Legion'),
                        const SizedBox(height: 2),
                        Text(
                          characterName ?? tr('EVE 角色'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: state.busy
                        ? null
                        : () => ref
                              .read(sessionControllerProvider.notifier)
                              .logout(),
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: Text(tr('退出')),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Text(
                tr('选择你的军团工作区'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  '本机模式不依赖服务器。创建军团工作区需要当前 EVE 角色拥有 Director / CEO 权限；也可以使用管理员给你的邀请码加入。',
                ),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              if (state.error != null) ...[
                SessionErrorBanner(
                  message: state.error!,
                  onDismiss: () =>
                      ref.read(sessionControllerProvider.notifier).clearError(),
                ),
                const SizedBox(height: 16),
              ],
              GlassPanel(
                glowColor: AppColors.accent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.add_business_rounded,
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('创建军团工作区'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                tr('当前角色所属的军团'),
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: state.busy
                            ? null
                            : () => ref
                                  .read(sessionControllerProvider.notifier)
                                  .createWorkspace(),
                        icon: const Icon(
                          Icons.rocket_launch_outlined,
                          size: 18,
                        ),
                        label: Text(tr('创建军团工作区')),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('使用邀请码加入'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr('由军团工作区管理员在 App 中生成的一次性邀请码。'),
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _inviteController,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: tr('粘贴邀请码'),
                        prefixIcon: Icon(Icons.vpn_key_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: state.busy
                            ? null
                            : () => ref
                                  .read(sessionControllerProvider.notifier)
                                  .redeemInvite(_inviteController.text),
                        icon: const Icon(Icons.group_add_outlined, size: 18),
                        label: Text(tr('兑换邀请码')),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.tips_and_updates_outlined,
                    size: 16,
                    color: AppColors.textFaint,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('进入工作区后，还需要用 EVE 角色单独授权军团数据，主机才能同步资产、钱包和建筑。'),
                      style: TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 11.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
