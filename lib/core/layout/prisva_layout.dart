import 'package:flutter/widgets.dart';

/// Responsive geometry rules preventing pixel overflow across all Android screens.
class PrisvaLayout {
  PrisvaLayout._();

  /// Adaptive poster grid columns for phones, foldables, and tablets.
  static int posterColumns(double maxWidth) {
    if (maxWidth < 340) return 2;
    if (maxWidth < 650) return 3;
    if (maxWidth < 960) return 4;
    return 5;
  }

  /// Adaptive card width for horizontal 16:9 Continue Watching rails.
  static double continueCardWidth(double maxWidth) {
    if (maxWidth < 360) return (maxWidth - 44) * 0.56;
    if (maxWidth < 650) return (maxWidth - 44) * 0.48;
    return 220;
  }

  /// Adaptive poster card width for horizontal 2:3 rails.
  static double posterRailWidth(double maxWidth) {
    if (maxWidth < 360) return (maxWidth - 56) / 2.4;
    if (maxWidth < 650) return (maxWidth - 56) / 3.0;
    return 152;
  }

  /// Clamped hero height that adapts to short and tall phone viewports cleanly.
  static double heroHeight(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return (height * 0.56).clamp(380.0, 520.0);
  }

  /// Constrains extreme accessibility font scales on fixed pill/tab chrome only.
  static TextScaler clampedChromeTextScaler(
    BuildContext context, {
    double maxFactor = 1.2,
  }) {
    return MediaQuery.textScalerOf(
      context,
    ).clamp(minScaleFactor: 0.9, maxScaleFactor: maxFactor);
  }
}
