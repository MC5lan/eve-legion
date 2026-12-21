import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/space_backdrop.dart';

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
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('EVE LEGION'),
                        const SizedBox(height: 6),
                        Text(
                          characterName ?? 'EVE 角色',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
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
                    label: const Text('退出'),
                  ),
                ],
              ),
              const SizedBox(height: 38),
              const Text(
                '选择你的军团工作区',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '本机模式不依赖服务器。创建军团工作区需要当前 EVE 角色拥有 Director / CEO 权限；也可以使用管理员给你的邀请码加入。',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13.5,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 26),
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
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '创建军团工作区',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                '当前角色所属的军团',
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
                    FilledButton.icon(
                      onPressed: state.busy
                          ? null
                          : () => ref
                                .read(sessionControllerProvider.notifier)
                                .createWorkspace(),
                      icon: const Icon(Icons.rocket_launch_outlined),
                      label: const Text('创建军团工作区'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '使用邀请码加入',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '由军团工作区管理员在 App 中生成的一次性邀请码。',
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
                      decoration: const InputDecoration(
                        hintText: '粘贴邀请码',
                        prefixIcon: Icon(Icons.vpn_key_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: state.busy
                          ? null
                          : () => ref
                                .read(sessionControllerProvider.notifier)
                                .redeemInvite(_inviteController.text),
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text('兑换邀请码'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Row(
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
                      '进入工作区后，还需要用 EVE 角色单独授权军团数据，主机才能同步资产、钱包和建筑。',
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
