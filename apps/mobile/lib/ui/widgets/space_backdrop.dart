import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';

/// Marks routes that live inside the desktop content shell (beside the
/// persistent sidebar). Secondary pages use this to fill the content area
/// instead of rendering as a narrow phone column.
class DesktopContentScope extends InheritedWidget {
  const DesktopContentScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool isEnabled(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<DesktopContentScope>()
            ?.enabled ??
        false;
  }

  @override
  bool updateShouldNotify(DesktopContentScope oldWidget) =>
      enabled != oldWidget.enabled;
}

/// Clean white canvas. Kept as a wrapper so existing screens share one
/// background and stay free of gradients, stars or dark translucent layers.
class SpaceBackdrop extends StatelessWidget {
  const SpaceBackdrop({
    super.key,
    required this.child,
    this.desktopMaxWidth = 1040,
  });

  final Widget child;
  final double desktopMaxWidth;

  @override
  Widget build(BuildContext context) {
    if (DesktopContentScope.isEnabled(context)) {
      return ColoredBox(
        color: const Color(0xFFF5F5F7),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: SizedBox.expand(child: child),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= AppLayout.desktopBreakpoint;
        final wide = constraints.maxWidth > 640;
        final width = desktop
            ? desktopMaxWidth.clamp(0.0, constraints.maxWidth)
            : (wide ? 560.0 : constraints.maxWidth);
        return ColoredBox(
          color: (wide || desktop)
              ? const Color(0xFFF2F2F7)
              : AppColors.background,
          child: Center(
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: ColoredBox(color: AppColors.background, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Flat white iOS-style card with a hairline border and a faint shadow.
/// [glowColor] tints the card very softly for status/alert emphasis.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.glowColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius < 16 ? 16.0 : (radius > 28 ? 28.0 : radius);
    final tint = glowColor;
    return Container(
      decoration: BoxDecoration(
        color: tint == null
            ? Colors.white
            : Color.lerp(Colors.white, tint, 0.055),
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(
          color: tint == null
              ? AppColors.line
              : Color.lerp(AppColors.line, tint, 0.22)!,
          width: 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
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
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD5D0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.danger,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF8A1F18),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 16),
            color: AppColors.danger,
            style: IconButton.styleFrom(
              backgroundColor: Colors.transparent,
              minimumSize: const Size(30, 30),
              padding: EdgeInsets.zero,
            ),
            tooltip: tr('关闭'),
          ),
        ],
      ),
    );
  }
}

/// Quiet grouped section label (iOS footnote style).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.05,
        height: 1.3,
      ),
    );
  }
}

/// EVE Legion brand mark: black rounded squircle with a white shield glyph.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(size * 0.30),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(Icons.shield_rounded, color: Colors.white, size: size * 0.50),
    );
  }
}
