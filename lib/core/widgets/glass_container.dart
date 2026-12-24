import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/widgets/glass_surface.dart';

/// Backward-compatible wrapper delegating to [GlassSurface] so all floating
/// chrome shares one [RepaintBoundary]-isolated, clamped blur implementation.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.blurSigma = 22.0,
    this.fillColor,
    this.width,
    this.height,
    this.style = GlassStyle.clear,
    this.keepGlassChrome = false,
    this.onDarkMedia = false,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final Color? fillColor;
  final double? width;
  final double? height;
  final GlassStyle style;
  final bool keepGlassChrome;
  final bool onDarkMedia;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      style: style,
      borderRadius: borderRadius,
      padding: padding,
      blurSigma: blurSigma <= 0 ? 0.0 : null,
      fillColor: fillColor,
      width: width,
      height: height,
      keepGlassChrome: keepGlassChrome,
      onDarkMedia: onDarkMedia,
      child: child,
    );
  }
}
