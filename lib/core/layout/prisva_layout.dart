import 'package:flutter/widgets.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';

/// Responsive geometry rules preventing pixel overflow across all Android screens.
class PrisvaLayout {
  PrisvaLayout._();

  /// Adaptive poster grid columns for phones, foldables, and tablets.
  static int posterColumns(
    double maxWidth, {
    PrisvaCardSizePreset preset = PrisvaCardSizePreset.balanced,
  }) {
    final base = switch (maxWidth) {
      < 340 => 2,
      < 650 => 3,
      < 960 => 4,
      _ => 5,
    };
    return switch (preset) {
      PrisvaCardSizePreset.compact => (base + 1).clamp(2, 6),
      PrisvaCardSizePreset.balanced => base,
      PrisvaCardSizePreset.largeCinema => (base - 1).clamp(2, 5),
    };
  }

  /// Adaptive card width for horizontal 16:9 Continue Watching rails.
  static double continueCardWidth(double maxWidth) {
    return (maxWidth - 48).clamp(180.0, 232.0);
  }

  /// Adaptive poster card width for horizontal 2:3 rails respecting user density.
  static double posterRailWidth(
    double maxWidth, {
    PrisvaCardSizePreset preset = PrisvaCardSizePreset.balanced,
  }) {
    final base = maxWidth < 360
        ? (maxWidth - 40) / 2.35
        : (maxWidth < 650 ? ((maxWidth - 32 + 12) / 2.55) - 12 : 156.0);
    return switch (preset) {
      PrisvaCardSizePreset.compact => (base * 0.84).clamp(96.0, 140.0),
      PrisvaCardSizePreset.balanced => base.clamp(112.0, 168.0),
      PrisvaCardSizePreset.largeCinema => (base * 1.18).clamp(136.0, 198.0),
    };
  }

  /// Adaptive width for 3:4 Top 10 Ranked cards.
  static double top10CardWidth(
    double maxWidth, {
    PrisvaCardSizePreset preset = PrisvaCardSizePreset.balanced,
  }) {
    final base = maxWidth < 360 ? 132.0 : (maxWidth < 650 ? 154.0 : 176.0);
    return switch (preset) {
      PrisvaCardSizePreset.compact => base * 0.88,
      PrisvaCardSizePreset.balanced => base,
      PrisvaCardSizePreset.largeCinema => base * 1.14,
    };
  }

  /// Adaptive width for 16:9 Spotlight / Featured Trailer cards.
  static double spotlightCardWidth(double maxWidth) {
    if (maxWidth < 360) return (maxWidth - 48).clamp(210.0, 250.0);
    if (maxWidth < 650) return (maxWidth - 72).clamp(248.0, 286.0);
    return 320.0;
  }

  /// Adaptive hero height (`55%-62%` default) supporting compact, standard, cinema tall, and banner styles.
  static double heroHeight(
    BuildContext context, {
    PrisvaHeroHeightMode mode = PrisvaHeroHeightMode.standard,
    PrisvaHeroStyle style = PrisvaHeroStyle.framedCarousel,
  }) {
    final height = MediaQuery.sizeOf(context).height;
    final base = switch (mode) {
      PrisvaHeroHeightMode.compact => (height * 0.43).clamp(320.0, 395.0),
      PrisvaHeroHeightMode.standard => (height * 0.56).clamp(410.0, 520.0),
      PrisvaHeroHeightMode.cinemaTall => (height * 0.62).clamp(450.0, 580.0),
    };
    if (style == PrisvaHeroStyle.compactBanner) {
      return (base * 0.78).clamp(300.0, 390.0);
    }
    return base;
  }

  /// Constrains extreme accessibility font scales on fixed pill/tab chrome only.
  static TextScaler clampedChromeTextScaler(
    BuildContext context, {
    double maxFactor = 1.2,
  }) {
    return MediaQuery.textScalerOf(context)
        .clamp(minScaleFactor: 0.9, maxScaleFactor: maxFactor);
  }
}
