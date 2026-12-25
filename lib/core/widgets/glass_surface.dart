import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

enum GlassStyle { clear, crystal, frosted, tinted, solid }

/// Unified, performance-safe floating surface for chrome, sheets, and bars.
/// Wraps [BackdropFilter] in [RepaintBoundary], clamps blur sigma <= 24.0,
/// and adapts cleanly across all [PrisvaDesignStyle] presets.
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
    this.fillColor,
    this.keepGlassChrome = false,
    this.onDarkMedia = false,
  });

  final Widget child;
  final GlassStyle style;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double? blurSigma;
  final double? width;
  final double? height;
  final Color? tint;
  final Color? fillColor;
  final bool keepGlassChrome;
  final bool onDarkMedia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final radius = borderRadius ?? BorderRadius.circular(tokens.radiusSheet);
    final reduceTransparency =
        MediaQuery.highContrastOf(context) ||
        ref.watch(themeControllerProvider.select((s) => s.reduceTransparency));
    final hasBlurOverride = ref.watch(
      themeControllerProvider.select((s) => s.glassBlurSigma != null),
    );

    final isOpaquePreset =
        tokens.designStyle == PrisvaDesignStyle.oledCinema ||
        (!keepGlassChrome &&
            (tokens.designStyle == PrisvaDesignStyle.editorialMinimal ||
                tokens.designStyle == PrisvaDesignStyle.material3));

    final effectiveStyle = reduceTransparency
        ? GlassStyle.solid
        : (isOpaquePreset && tokens.glassBlurSigma <= 0.5 && blurSigma == null
              ? GlassStyle.solid
              : style);

    final baseFill =
        fillColor ??
        _fill(
          tokens,
          effectiveStyle,
          tint ?? tokens.accentPrimary,
          onDarkMedia: onDarkMedia,
        );
    final alpha = baseFill.a;
    final showRim =
        effectiveStyle != GlassStyle.solid &&
        (tokens.hasGlassRim || keepGlassChrome);

    final isCrystal = effectiveStyle == GlassStyle.crystal;
    final topRim = isCrystal
        ? Colors.white.withValues(alpha: tokens.isDark ? 0.50 : 0.82)
        : (onDarkMedia
              ? Colors.white.withValues(alpha: 0.54)
              : (showRim ? tokens.glassRimTopLeft : tokens.borderHairline));
    final bottomRim = isCrystal
        ? Colors.white.withValues(alpha: tokens.isDark ? 0.16 : 0.24)
        : (onDarkMedia
              ? Colors.white.withValues(alpha: 0.14)
              : (showRim ? tokens.glassRimBottomRight : tokens.borderHairline));

    final surface = CustomPaint(
      foregroundPainter: _GlassRimPainter(
        radius: radius,
        top: topRim,
        bottom: bottomRim,
        sheen: showRim || isCrystal,
      ),
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: isCrystal ? Alignment.topLeft : Alignment.topCenter,
            end: isCrystal ? Alignment.bottomRight : Alignment.bottomCenter,
            colors: isCrystal
                ? [
                    Colors.white.withValues(alpha: tokens.isDark ? 0.14 : 0.16),
                    Colors.white.withValues(alpha: tokens.isDark ? 0.04 : 0.03),
                  ]
                : [
                    baseFill.withValues(alpha: (alpha + 0.04).clamp(0.0, 1.0)),
                    baseFill.withValues(alpha: (alpha - 0.02).clamp(0.0, 1.0)),
                  ],
          ),
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );

    final activeSigma = tokens.glassBlurSigma > 0.5
        ? tokens.glassBlurSigma
        : (!hasBlurOverride &&
                  keepGlassChrome &&
                  tokens.designStyle != PrisvaDesignStyle.oledCinema
              ? 18.0
              : tokens.glassBlurSigma);
    final defaultStyleSigma = switch (effectiveStyle) {
      GlassStyle.clear => activeSigma,
      GlassStyle.crystal =>
        tokens.designStyle == PrisvaDesignStyle.oledCinema
            ? 0.0
            : (hasBlurOverride ? activeSigma : activeSigma.clamp(18.0, 24.0)),
      GlassStyle.frosted => (activeSigma * 1.15).clamp(0.0, 24.0),
      GlassStyle.tinted => (activeSigma * 0.85).clamp(0.0, 24.0),
      GlassStyle.solid => 0.0,
    };
    final sigma = effectiveStyle == GlassStyle.solid
        ? 0.0
        : (blurSigma ?? defaultStyleSigma).clamp(0.0, 24.0);

    final content = sigma <= 0.1
        ? surface
        : BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: surface,
          );

    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: isCrystal
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: tokens.isDark ? 0.28 : 0.12,
                    ),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : (tokens.hasAccentBorderGlow
                    ? [
                        BoxShadow(
                          color: tokens.accentPrimary.withValues(alpha: 0.18),
                          blurRadius: 18,
                          spreadRadius: 0,
                        ),
                      ]
                    : (tokens.isDark
                          ? const []
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ])),
        ),
        child: ClipRRect(borderRadius: radius, child: content),
      ),
    );
  }

  static Color _fill(
    PrisvaTokens tokens,
    GlassStyle style,
    Color tint, {
    bool onDarkMedia = false,
  }) {
    if (style == GlassStyle.crystal) {
      return Colors.transparent;
    }
    if (style == GlassStyle.solid) {
      return onDarkMedia
          ? const Color(0xD912141B)
          : tokens.surfaceElevated.withValues(alpha: 0.96);
    }
    if (onDarkMedia) {
      return Colors.white.withValues(
        alpha: (tokens.glassOpacity * 0.44).clamp(0.12, 0.30),
      );
    }
    if (tokens.isDark) {
      return switch (style) {
        GlassStyle.clear => tokens.surfaceElevated.withValues(
          alpha: tokens.glassOpacity,
        ),
        GlassStyle.crystal => Colors.transparent,
        GlassStyle.frosted => tokens.surfaceElevated.withValues(
          alpha: (tokens.glassOpacity + 0.08).clamp(0.12, 0.85),
        ),
        GlassStyle.tinted => tint.withValues(alpha: 0.26),
        GlassStyle.solid => tokens.surfaceElevated,
      };
    }
    return switch (style) {
      GlassStyle.clear => Colors.white.withValues(
        alpha: tokens.glassOpacity.clamp(0.12, 0.72),
      ),
      GlassStyle.crystal => Colors.transparent,
      GlassStyle.frosted => Colors.white.withValues(
        alpha: (tokens.glassOpacity + 0.08).clamp(0.18, 0.78),
      ),
      GlassStyle.tinted => tint.withValues(alpha: 0.24),
      GlassStyle.solid => tokens.surfaceElevated,
    };
  }
}

class GlassBottomScrim extends StatelessWidget {
  const GlassBottomScrim({super.key, this.height = 104});

  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final canvas = tokens.canvas;
    return IgnorePointer(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              canvas.withValues(alpha: 0),
              canvas.withValues(alpha: tokens.isDark ? 0.84 : 0.62),
            ],
            stops: const [0.22, 0.94],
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
