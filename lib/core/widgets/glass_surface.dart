import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

enum GlassStyle { clear, frosted, tinted, solid }

class GlassSurface extends ConsumerWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.style = GlassStyle.clear,
    this.borderRadius,
    this.padding,
    this.blurSigma,
    this.width,
    this.height,
    this.tint,
  });

  final Widget child;
  final GlassStyle style;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double? blurSigma;
  final double? width;
  final double? height;
  final Color? tint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final radius = borderRadius ?? BorderRadius.circular(tokens.radiusSheet);
    final reduceTransparency =
        MediaQuery.highContrastOf(context) ||
        ref.watch(themeControllerProvider.select((s) => s.reduceTransparency));
    final effectiveStyle = reduceTransparency ? GlassStyle.solid : style;
    final fill = _fill(tokens, effectiveStyle, tint ?? tokens.accentPrimary);
    final alpha = fill.a;
    final surface = CustomPaint(
      foregroundPainter: _GlassRimPainter(
        radius: radius,
        top: Colors.white.withValues(alpha: tokens.isDark ? 0.5 : 0.8),
        bottom: (tokens.isDark ? Colors.white : Colors.black).withValues(
          alpha: tokens.isDark ? 0.08 : 0.1,
        ),
        sheen: effectiveStyle != GlassStyle.solid,
      ),
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              fill.withValues(alpha: (alpha + 0.04).clamp(0.0, 1.0)),
              fill.withValues(alpha: (alpha - 0.02).clamp(0.0, 1.0)),
            ],
          ),
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
    final sigma = effectiveStyle == GlassStyle.solid
        ? 0.0
        : (blurSigma ??
              switch (effectiveStyle) {
                GlassStyle.clear => 26.0,
                GlassStyle.frosted => 28.0,
                GlassStyle.tinted => 20.0,
                GlassStyle.solid => 0.0,
              });
    final content = sigma == 0
        ? surface
        : BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: surface,
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: tokens.isDark
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: ClipRRect(borderRadius: radius, child: content),
    );
  }

  static Color _fill(PrisvaTokens tokens, GlassStyle style, Color tint) {
    if (style == GlassStyle.solid) {
      return tokens.surfaceElevated.withValues(alpha: 0.96);
    }
    if (tokens.isDark) {
      return switch (style) {
        GlassStyle.clear => Colors.white.withValues(alpha: 0.12),
        GlassStyle.frosted => Colors.white.withValues(alpha: 0.2),
        GlassStyle.tinted => tint.withValues(alpha: 0.26),
        GlassStyle.solid => tokens.surfaceElevated,
      };
    }
    return switch (style) {
      GlassStyle.clear => Colors.white.withValues(alpha: 0.36),
      GlassStyle.frosted => Colors.white.withValues(alpha: 0.6),
      GlassStyle.tinted => tint.withValues(alpha: 0.22),
      GlassStyle.solid => tokens.surfaceElevated,
    };
  }
}

class GlassBottomScrim extends StatelessWidget {
  const GlassBottomScrim({super.key, this.height = 170});

  final double height;

  @override
  Widget build(BuildContext context) {
    final canvas = context.tokens.canvas;
    return IgnorePointer(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              canvas.withValues(alpha: 0),
              canvas.withValues(alpha: 0.88),
            ],
            stops: const [0, 0.75],
          ),
        ),
      ),
    );
  }
}

class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({
    required this.radius,
    required this.top,
    required this.bottom,
    required this.sheen,
  });

  final BorderRadius radius;
  final Color top;
  final Color bottom;
  final bool sheen;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shape = radius.toRRect(rect).deflate(0.5);
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ).createShader(rect),
    );
    if (!sheen) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height * 0.45));
    canvas.drawRRect(
      shape.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassRimPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.top != top ||
      oldDelegate.bottom != bottom ||
      oldDelegate.sheen != sheen;
}
