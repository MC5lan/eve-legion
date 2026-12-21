import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'space_backdrop.dart';
import '../../l10n/l10n.dart';

class ModuleLocked extends StatelessWidget {
  const ModuleLocked({super.key, required this.title, required this.roles});

  final String title;
  final Set<String> roles;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  color: AppColors.amber,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                trf('当前角色不能查看{0}', [title]),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  '可见范围默认跟随 EVE 游戏角色。需要相应军团职位；如果 CEO / 总监在 App 中给你设置了例外授权，也可以看到对应模块。',
                ),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 14),
              SectionLabel(tr('当前游戏角色')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: roles.isEmpty
                    ? [
                        Chip(
                          label: Text(tr('无特殊军团角色')),
                          visualDensity: VisualDensity.compact,
                        ),
                      ]
                    : [
                        for (final role in roles)
                          Chip(
                            label: Text(role),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
