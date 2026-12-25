import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/widgets/glass_surface.dart';

/// Backward-compatible wrapper delegating to [GlassSurface].
/// Defaults `blurSigma` to `0.0` so scrolling cards keep Liquid Glass rims and
/// gradients without per-card `BackdropFilter` raster stalls; pass `enableBlur: true`
/// (or a positive `blurSigma`) on static floating chrome and sheets.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.blurSigma = 0.0,
    this.enableBlur = false,
    this.fillColor,
    this.width,
    this.height,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final bool enableBlur;
  final Color? fillColor;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final effectiveBlur = enableBlur
        ? (blurSigma <= 0 ? 20.0 : blurSigma)
        : (blurSigma > 0 ? blurSigma : 0.0);
    return GlassSurface(
      borderRadius: borderRadius,
      padding: padding,
      blurSigma: effectiveBlur,
      fillColor: fillColor,
      width: width,
      height: height,
      child: child,
    );
  }
}
