import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Deep-space backdrop with a slow, low-cost star drift and soft nebula glow.
class SpaceBackdrop extends StatefulWidget {
  const SpaceBackdrop({super.key, required this.child});

  final Widget child;

  @override
  State<SpaceBackdrop> createState() => _SpaceBackdropState();
}

class _SpaceBackdropState extends State<SpaceBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 70),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) =>
                CustomPaint(painter: _SpacePainter(_controller.value)),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _SpacePainter extends CustomPainter {
  _SpacePainter(this.progress);

  final double progress;

  static final List<_Star> _stars = List.generate(96, (i) {
    final random = math.Random(0xE7E + i * 977);
    return _Star(
      x: random.nextDouble(),
      y: random.nextDouble(),
      radius: 0.45 + random.nextDouble() * 1.2,
      phase: random.nextDouble() * math.pi * 2,
      drift: 0.02 + random.nextDouble() * 0.06,
      warmth: random.nextDouble(),
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF02040A), Color(0xFF071122), Color(0xFF040812)],
          stops: [0, 0.48, 1],
        ).createShader(rect),
    );

    _glow(
      canvas,
      Offset(size.width * 0.84, size.height * 0.16),
      size.width * 0.72,
      const Color(0xFF705CFF).withValues(alpha: 0.18),
    );
    _glow(
      canvas,
      Offset(size.width * 0.06, size.height * 0.7),
      size.width * 0.78,
      const Color(0xFF1BC8E8).withValues(alpha: 0.13),
    );
    _glow(
      canvas,
      Offset(size.width * 0.6, size.height * 0.94),
      size.width * 0.55,
      const Color(0xFF2A4FFF).withValues(alpha: 0.08),
    );

    for (final star in _stars) {
      final twinkle =
          0.32 +
          0.68 *
              (0.5 +
                  0.5 *
                      math.sin(
                        star.phase + progress * math.pi * 2 * star.drift * 8,
                      ));
      final color = Color.lerp(
        const Color(0xFFC7E8FF),
        const Color(0xFFFFE6C2),
        star.warmth * 0.55,
      )!.withValues(alpha: twinkle * 0.8);
      canvas.drawCircle(
        Offset(
          star.x * size.width,
          ((star.y + progress * star.drift) % 1) * size.height,
        ),
        star.radius,
        Paint()..color = color,
      );
    }
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
        .createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SpacePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _Star {
  const _Star({
    required this.x,
    required this.y,
    required this.radius,
    required this.phase,
    required this.drift,
    required this.warmth,
  });

  final double x;
  final double y;
  final double radius;
  final double phase;
  final double drift;
  final double warmth;
}

/// Shared frosted panel used by the whole client.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
    this.glowColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.surface.withValues(alpha: 0.80),
                AppColors.surfaceLow.withValues(alpha: 0.64),
              ],
            ),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: (glowColor ?? AppColors.accent).withValues(
                alpha: glowColor == null ? 0.13 : 0.36,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: (glowColor ?? AppColors.accent).withValues(
                  alpha: glowColor == null ? 0.04 : 0.12,
                ),
                blurRadius: 28,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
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
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.36)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              color: AppColors.danger,
              size: 19,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 18),
            color: AppColors.textMuted,
            tooltip: '关闭',
          ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.8,
      ),
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 86});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFF17385A), Color(0xFF0A1426)],
        ),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.22),
            blurRadius: 34,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.72,
            height: size * 0.72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.22),
              ),
            ),
          ),
          Icon(
            Icons.auto_awesome_rounded,
            color: AppColors.accent,
            size: size * 0.42,
          ),
        ],
      ),
    );
  }
}
