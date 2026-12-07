import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

/// Performance-safe frosted Liquid Glass surface for floating chrome only.
///
/// Never place inside scrolling ListView/GridView card builders.
class GlassContainer extends ConsumerWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.blurSigma = 22.0,
    this.fillColor,
    this.width,
    this.height,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final Color? fillColor;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final reduceTransparency =
        MediaQuery.highContrastOf(context) ||
        ref.watch(themeControllerProvider.select((s) => s.reduceTransparency));

    final effectiveRadius =
        borderRadius ?? BorderRadius.circular(tokens.radiusSheet);
    final effectiveFill = fillColor ?? tokens.glassFill;

    final surface = CustomPaint(
      foregroundPainter: _SpecularRimPainter(
        borderRadius: effectiveRadius,
        topLeftColor: tokens.glassRimTopLeft,
        bottomRightColor: tokens.glassRimBottomRight,
      ),
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          color: reduceTransparency
              ? tokens.surfaceElevated.withValues(alpha: 0.96)
              : effectiveFill,
          borderRadius: effectiveRadius,
          boxShadow: tokens.isDark
              ? const []
              : [
                  BoxShadow(
                    color: tokens.borderHairline,
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: child,
        ),
      ),
    );

    if (reduceTransparency || blurSigma <= 0) {
      return ClipRRect(borderRadius: effectiveRadius, child: surface);
    }

    return ClipRRect(
      borderRadius: effectiveRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: surface,
      ),
    );
  }
}

class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.borderRadius,
    required this.topLeftColor,
    required this.bottomRightColor,
  });

  final BorderRadius borderRadius;
  final Color topLeftColor;
  final Color bottomRightColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(0.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [topLeftColor, bottomRightColor],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.topLeftColor != topLeftColor ||
        oldDelegate.bottomRightColor != bottomRightColor;
  }
}
