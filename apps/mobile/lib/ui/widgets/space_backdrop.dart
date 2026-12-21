import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';

/// Static app background. Kept as a wrapper so existing screens keep a single
/// consistent backdrop without animated stars or expensive blur layers.
class SpaceBackdrop extends StatelessWidget {
  const SpaceBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: AppColors.voidSpace, child: child);
  }
}

/// Flat surface card used across the client.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 14,
    this.glowColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius > 16 ? 14.0 : radius;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(
          color: glowColor?.withValues(alpha: 0.45) ?? AppColors.line,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class SessionErrorBanner extends StatelessWidget {
  const SessionErrorBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 17),
            color: AppColors.textMuted,
            tooltip: tr('关闭'),
          ),
        ],
      ),
    );
  }
}

/// Quiet page/section eyebrow label (no forced uppercase or letter spacing).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.3,
      ),
    );
  }
}

/// EVE Legion brand mark: a flat rounded badge with a shield glyph.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.shield_rounded,
        color: AppColors.accent,
        size: size * 0.52,
      ),
    );
  }
}
