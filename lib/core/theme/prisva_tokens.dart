import 'dart:math' as math;
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:material_ui/material_ui.dart';

/// Curated luxury color moods — expanded with universal customization support.
enum PrisvaMood {
  platinum('Liquid Platinum', Color(0xFFEBEBF5), Color(0xFF2C2C2E)),
  bronze('Champagne Bronze', Color(0xFFC89D54), Color(0xFF8C6220)),
  emerald('Obsidian Emerald', Color(0xFF34D399), Color(0xFF047857)),
  crimson('Velvet Crimson', Color(0xFFFF375F), Color(0xFFC81E45)),
  cyan('Cyber Cyan', Color(0xFF22D3EE), Color(0xFF0E7490)),
  amethyst('Royal Amethyst', Color(0xFFA855F7), Color(0xFF6D28D9)),
  coral('Sunset Coral', Color(0xFFFB7185), Color(0xFFBE123C)),
  cobalt('Electric Cobalt', Color(0xFF60A5FA), Color(0xFF1D4ED8));

  const PrisvaMood(this.label, this.darkSwatch, this.lightSwatch);

  final String label;
  final Color darkSwatch;
  final Color lightSwatch;
}

/// Overall UI aesthetic preset selectable in Appearance Studio.
enum PrisvaDesignStyle {
  liquidGlass('Liquid Glass', 'Frosted blur & specular rims'),
  oledCinema('OLED Cinema', 'Pure black, zero blur, sharp focus'),
  editorialMinimal('Editorial Minimal', 'Clean matte surfaces & whitespace'),
  material3('Material 3', 'Expressive tonal surface elevation'),
  neonDepth('Neon Depth', 'Glowing borders & 3D depth');

  const PrisvaDesignStyle(this.label, this.subtitle);

  final String label;
  final String subtitle;
}

enum PrisvaCardRadiusPreset {
  sharp('Sharp', 0.6),
  standard('Standard', 1.0),
  soft('Soft', 1.45);

  const PrisvaCardRadiusPreset(this.label, this.scale);

  final String label;
  final double scale;
}

enum PrisvaCardSizePreset {
  compact('Compact'),
  balanced('Balanced'),
  largeCinema('Large');

  const PrisvaCardSizePreset(this.label);
  final String label;
}

enum PrisvaHeroStyle {
  framedCarousel('3D Framed'),
  fullBleed('Full-Bleed'),
  compactBanner('Compact');

  const PrisvaHeroStyle(this.label);
  final String label;
}

enum PrisvaHeroHeightMode {
  compact('Compact'),
  standard('Standard'),
  cinemaTall('Cinema Tall');

  const PrisvaHeroHeightMode(this.label);
  final String label;
}

enum PrisvaCategoryBarPosition {
  topHeader('Top Bar'),
  belowHero('Below Hero'),
  hidden('Hidden');

  const PrisvaCategoryBarPosition(this.label);
  final String label;
}

enum PrisvaHeroPreviewMode {
  off('Off'),
  wifiOnly('Wi-Fi Muted'),
  alwaysMuted('Always Muted');

  const PrisvaHeroPreviewMode(this.label);
  final String label;
}

enum PrisvaBottomNavStyle {
  liquidCapsule('Liquid Pill'),
  classicDocked('Docked Bar'),
  floatingDots('Floating Dots'),
  m3Expressive('Material 3'),
  compactGesture('Minimal Pill');

  const PrisvaBottomNavStyle(this.label);
  final String label;
}

enum PrisvaNavSearchPlacement {
  detachedCircle('Floating'),
  inNavBar('In Bar'),
  topHeader('Top Bar');

  const PrisvaNavSearchPlacement(this.label);
  final String label;
}

enum PrisvaNavLabelMode {
  always('Always'),
  activeOnly('Active'),
  iconsOnly('Icons');

  const PrisvaNavLabelMode(this.label);
  final String label;
}

enum PrisvaNavScrollBehavior {
  minimize('Minimize'),
  hide('Auto-Hide'),
  pinned('Pinned');

  const PrisvaNavScrollBehavior(this.label);
  final String label;
}

/// Complete W3C-inspired semantic design token contract for Prisva.
@immutable
class PrisvaTokens extends ThemeExtension<PrisvaTokens> {
  const PrisvaTokens({
    required this.brightness,
    required this.mood,
    required this.designStyle,
    required this.canvas,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceElevated,
    required this.borderHairline,
    required this.glassFill,
    required this.glassRimTopLeft,
    required this.glassRimBottomRight,
    required this.glassBlurSigma,
    required this.glassOpacity,
    required this.hasGlassRim,
    required this.hasAccentBorderGlow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentPrimary,
    required this.onAccent,
    required this.accentSecondary,
    required this.success,
    required this.warning,
    required this.danger,
    required this.scrimTop,
    required this.scrimBottom,
    required this.heroTextPrimary,
    required this.heroTextSecondary,
    required this.radiusSm,
    required this.radiusCard,
    required this.radiusSheet,
    required this.radiusHero,
    required this.radiusPill,
    required this.gutterXs,
    required this.gutterSm,
    required this.gutterMd,
    required this.gutterLg,
    required this.gutterXl,
    required this.displayHero,
    required this.titleSection,
    required this.titleCard,
    required this.bodyPrimary,
    required this.metaLabel,
    required this.badgeMicro,
  });

  final Brightness brightness;
  final PrisvaMood mood;
  final PrisvaDesignStyle designStyle;
  final Color canvas;
  final Color surface;
  final Color surfaceLow;
  final Color surfaceElevated;
  final Color borderHairline;
  final Color glassFill;
  final Color glassRimTopLeft;
  final Color glassRimBottomRight;
  final double glassBlurSigma;
  final double glassOpacity;
  final bool hasGlassRim;
  final bool hasAccentBorderGlow;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentPrimary;
  final Color onAccent;
  final Color accentSecondary;
  final Color success;
  final Color warning;
  final Color danger;
  final Color scrimTop;
  final Color scrimBottom;
  final Color heroTextPrimary;
  final Color heroTextSecondary;

  final double radiusSm;
  final double radiusCard;
  final double radiusSheet;
  final double radiusHero;
  final double radiusPill;

  final double gutterXs;
  final double gutterSm;
  final double gutterMd;
  final double gutterLg;
  final double gutterXl;

  final TextStyle displayHero;
  final TextStyle titleSection;
  final TextStyle titleCard;
  final TextStyle bodyPrimary;
  final TextStyle metaLabel;
  final TextStyle badgeMicro;

  bool get isDark => brightness == Brightness.dark;

  static double contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final bright = math.max(l1, l2);
    final dark = math.min(l1, l2);
    return (bright + 0.05) / (dark + 0.05);
  }

  /// Ensures `>= 4.5:1` foreground contrast on arbitrary user-selected colors.
  static Color bestOnColor(Color background) {
    const darkInk = Color(0xFF0B0B0C);
    const lightInk = Color(0xFFFFFFFF);
    return contrastRatio(darkInk, background) >=
            contrastRatio(lightInk, background)
        ? darkInk
        : lightInk;
  }

  /// Adjusts custom accent brightness slightly if needed so `bestOnColor` hits >= 4.5:1.
  static Color ensureAccessibleAccent(Color raw, {required bool isDark}) {
    if (contrastRatio(bestOnColor(raw), raw) >= 4.5) return raw;
    final hsl = HSLColor.fromColor(raw);
    var l = hsl.lightness;
    for (var i = 0; i < 12; i++) {
      l = isDark ? (l + 0.05).clamp(0.0, 0.92) : (l - 0.05).clamp(0.12, 1.0);
      final candidate = hsl.withLightness(l).toColor();
      if (contrastRatio(bestOnColor(candidate), candidate) >= 4.5) {
        return candidate;
      }
    }
    return raw;
  }

  /// Builds a contrast-verified token set for [brightness], [mood], [designStyle],
  /// and optional user-defined custom colors & geometry overrides.
  factory PrisvaTokens.resolve({
    required Brightness brightness,
    required PrisvaMood mood,
    PrisvaDesignStyle designStyle = PrisvaDesignStyle.liquidGlass,
    bool oledTrueBlack = false,
    Color? customAccentColor,
    Color? customSecondaryColor,
    Color? customCanvasColor,
    Color? customSurfaceColor,
    double? glassBlurOverride,
    double? glassOpacityOverride,
    double cardRadiusScale = 1.0,
  }) {
    final isDark = brightness == Brightness.dark;

    Color canvas;
    Color surface;
    Color surfaceLow;
    Color surfaceElevated;
    Color textPrimary;
    Color textSecondary;
    Color textMuted;
    Color accentPrimary;
    Color onAccent;
    Color accentSecondary;

    if (isDark) {
      switch (mood) {
        case PrisvaMood.platinum:
          canvas = const Color(0xFF0B0B0C);
          surface = const Color(0xFF161618);
          surfaceLow = const Color(0xFF121214);
          surfaceElevated = const Color(0xFF1C1C1E);
          textPrimary = const Color(0xFFF2F2F7);
          textSecondary = const Color(0xFFA1A1AA);
          textMuted = const Color(0xFF71717A);
          accentPrimary = const Color(0xFFEBEBF5);
          onAccent = const Color(0xFF0B0B0C);
          accentSecondary = const Color(0xFFC8C8D4);
        case PrisvaMood.bronze:
          canvas = const Color(0xFF0D0C0B);
          surface = const Color(0xFF1A1816);
          surfaceLow = const Color(0xFF141311);
          surfaceElevated = const Color(0xFF221F1C);
          textPrimary = const Color(0xFFF4F0EA);
          textSecondary = const Color(0xFFA59E95);
          textMuted = const Color(0xFF78716A);
          accentPrimary = const Color(0xFFC89D54);
          onAccent = const Color(0xFF0D0C0B);
          accentSecondary = const Color(0xFFE5B85C);
        case PrisvaMood.emerald:
          canvas = const Color(0xFF080A09);
          surface = const Color(0xFF121614);
          surfaceLow = const Color(0xFF0E110F);
          surfaceElevated = const Color(0xFF181E1B);
          textPrimary = const Color(0xFFF3F6F4);
          textSecondary = const Color(0xFF96A79E);
          textMuted = const Color(0xFF6B7B73);
          accentPrimary = const Color(0xFF34D399);
          onAccent = const Color(0xFF080A09);
          accentSecondary = const Color(0xFF6EE7B7);
        case PrisvaMood.crimson:
          canvas = const Color(0xFF0A0A0C);
          surface = const Color(0xFF141418);
          surfaceLow = const Color(0xFF101013);
          surfaceElevated = const Color(0xFF1D1D23);
          textPrimary = const Color(0xFFFAFAFA);
          textSecondary = const Color(0xFFA1A1AA);
          textMuted = const Color(0xFF71717A);
          accentPrimary = const Color(0xFFFF4D6D);
          onAccent = const Color(0xFF0A0A0C);
          accentSecondary = const Color(0xFFBF5AF2);
        case PrisvaMood.cyan:
          canvas = const Color(0xFF070B0E);
          surface = const Color(0xFF111820);
          surfaceLow = const Color(0xFF0C1218);
          surfaceElevated = const Color(0xFF18222D);
          textPrimary = const Color(0xFFF0F7FA);
          textSecondary = const Color(0xFF94A8B8);
          textMuted = const Color(0xFF647888);
          accentPrimary = const Color(0xFF22D3EE);
          onAccent = const Color(0xFF070B0E);
          accentSecondary = const Color(0xFF38BDF8);
        case PrisvaMood.amethyst:
          canvas = const Color(0xFF0A090E);
          surface = const Color(0xFF15131E);
          surfaceLow = const Color(0xFF100E17);
          surfaceElevated = const Color(0xFF1E1A2B);
          textPrimary = const Color(0xFFF6F3FA);
          textSecondary = const Color(0xFFA79EB8);
          textMuted = const Color(0xFF746B86);
          accentPrimary = const Color(0xFFC084FC);
          onAccent = const Color(0xFF0A090E);
          accentSecondary = const Color(0xFFE879F9);
        case PrisvaMood.coral:
          canvas = const Color(0xFF0E090A);
          surface = const Color(0xFF1C1315);
          surfaceLow = const Color(0xFF150E10);
          surfaceElevated = const Color(0xFF261A1D);
          textPrimary = const Color(0xFFFAF3F4);
          textSecondary = const Color(0xFFB49CA0);
          textMuted = const Color(0xFF816B6F);
          accentPrimary = const Color(0xFFFB7185);
          onAccent = const Color(0xFF0E090A);
          accentSecondary = const Color(0xFFFDBA74);
        case PrisvaMood.cobalt:
          canvas = const Color(0xFF07090F);
          surface = const Color(0xFF111623);
          surfaceLow = const Color(0xFF0C101A);
          surfaceElevated = const Color(0xFF181F31);
          textPrimary = const Color(0xFFF2F5FA);
          textSecondary = const Color(0xFF97A4BE);
          textMuted = const Color(0xFF66738E);
          accentPrimary = const Color(0xFF60A5FA);
          onAccent = const Color(0xFF07090F);
          accentSecondary = const Color(0xFF818CF8);
      }
    } else {
      switch (mood) {
        case PrisvaMood.platinum:
          canvas = const Color(0xFFF4F4F6);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFECECF0);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF1C1C1E);
          textSecondary = const Color(0xFF5A5A60);
          textMuted = const Color(0xFF73737A);
          accentPrimary = const Color(0xFF2C2C2E);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFF48484A);
        case PrisvaMood.bronze:
          canvas = const Color(0xFFF9F8F6);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFEFECE6);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF1C1917);
          textSecondary = const Color(0xFF5E5750);
          textMuted = const Color(0xFF78716C);
          accentPrimary = const Color(0xFF7C5515);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFFA37324);
        case PrisvaMood.emerald:
          canvas = const Color(0xFFF5F7F6);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFE9EFEC);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF121715);
          textSecondary = const Color(0xFF4F5E56);
          textMuted = const Color(0xFF6B7B73);
          accentPrimary = const Color(0xFF047857);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFF059669);
        case PrisvaMood.crimson:
          canvas = const Color(0xFFFAF9F7);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFF2EFEA);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF18181B);
          textSecondary = const Color(0xFF52525B);
          textMuted = const Color(0xFF71717A);
          accentPrimary = const Color(0xFFC81E45);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFF7C3AED);
        case PrisvaMood.cyan:
          canvas = const Color(0xFFF4F8FA);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFE7EFF4);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF0F172A);
          textSecondary = const Color(0xFF475569);
          textMuted = const Color(0xFF64748B);
          accentPrimary = const Color(0xFF0E7490);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFF0284C7);
        case PrisvaMood.amethyst:
          canvas = const Color(0xFFF8F6FB);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFEEEAF5);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF1B1626);
          textSecondary = const Color(0xFF584E6B);
          textMuted = const Color(0xFF726888);
          accentPrimary = const Color(0xFF6D28D9);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFF9333EA);
        case PrisvaMood.coral:
          canvas = const Color(0xFFFAF6F6);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFF3EAEB);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF1F1618);
          textSecondary = const Color(0xFF5F4E51);
          textMuted = const Color(0xFF7C6A6E);
          accentPrimary = const Color(0xFFBE123C);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFFEA580C);
        case PrisvaMood.cobalt:
          canvas = const Color(0xFFF4F7FB);
          surface = const Color(0xFFFFFFFF);
          surfaceLow = const Color(0xFFE8EEF7);
          surfaceElevated = const Color(0xFFFFFFFF);
          textPrimary = const Color(0xFF101828);
          textSecondary = const Color(0xFF475467);
          textMuted = const Color(0xFF667085);
          accentPrimary = const Color(0xFF1D4ED8);
          onAccent = const Color(0xFFFFFFFF);
          accentSecondary = const Color(0xFF4338CA);
      }
    }

    // Apply universal user custom seed / accent / canvas / surface overrides.
    if (customAccentColor != null) {
      final seeded = SeedColorScheme.fromSeeds(
        brightness: brightness,
        primaryKey: customAccentColor,
        secondaryKey: customSecondaryColor ?? customAccentColor,
        respectMonochromeSeed: true,
      );
      accentPrimary = ensureAccessibleAccent(
        isDark ? seeded.primary : seeded.primary,
        isDark: isDark,
      );
      onAccent = bestOnColor(accentPrimary);
      accentSecondary = customSecondaryColor ?? seeded.secondary;
    } else if (customSecondaryColor != null) {
      accentSecondary = customSecondaryColor;
    }

    if (oledTrueBlack && isDark) {
      canvas = const Color(0xFF000000);
      surface = const Color(0xFF0A0A0D);
      surfaceLow = const Color(0xFF060608);
      surfaceElevated = const Color(0xFF141418);
    }

    if (customCanvasColor != null) {
      canvas = customCanvasColor;
      final canvasIsDark = canvas.computeLuminance() < 0.35;
      if (contrastRatio(textPrimary, canvas) < 7.0) {
        textPrimary = bestOnColor(canvas);
      }
      if (customSurfaceColor == null) {
        surface = Color.lerp(
          canvas,
          canvasIsDark ? Colors.white : Colors.black,
          canvasIsDark ? 0.07 : 0.04,
        )!;
        surfaceLow = Color.lerp(
          canvas,
          canvasIsDark ? Colors.white : Colors.black,
          0.03,
        )!;
        surfaceElevated = Color.lerp(
          canvas,
          canvasIsDark ? Colors.white : Colors.black,
          canvasIsDark ? 0.12 : 0.06,
        )!;
        if (contrastRatio(textSecondary, surface) < 4.5) {
          textSecondary = canvasIsDark
              ? const Color(0xFFD4D4D8)
              : const Color(0xFF3F3F46);
        }
      }
    }

    if (customSurfaceColor != null) {
      surface = customSurfaceColor;
      final surfIsDark = surface.computeLuminance() < 0.35;
      surfaceElevated = Color.lerp(
        customSurfaceColor,
        surfIsDark ? Colors.white : Colors.black,
        surfIsDark ? 0.08 : 0.03,
      )!;
      if (contrastRatio(textSecondary, surface) < 4.5) {
        textSecondary = surfIsDark
            ? const Color(0xFFD4D4D8)
            : const Color(0xFF3F3F46);
      }
    }

    if (designStyle == PrisvaDesignStyle.oledCinema && isDark) {
      canvas = const Color(0xFF000000);
      surface = const Color(0xFF0B0B0E);
      surfaceLow = const Color(0xFF060608);
      surfaceElevated = const Color(0xFF151519);
    } else if (designStyle == PrisvaDesignStyle.material3) {
      final m3 = SeedColorScheme.fromSeeds(
        brightness: brightness,
        primaryKey: customAccentColor ?? accentPrimary,
        secondaryKey: customSecondaryColor ?? accentSecondary,
        respectMonochromeSeed: true,
      );
      if (customCanvasColor == null && !oledTrueBlack) {
        canvas = m3.surface;
      }
      if (customSurfaceColor == null) {
        surface = m3.surfaceContainer;
        surfaceLow = m3.surfaceContainerLow;
        surfaceElevated = m3.surfaceContainerHigh;
      }
      if (contrastRatio(textPrimary, canvas) < 7.0) {
        textPrimary = bestOnColor(canvas);
      }
      if (contrastRatio(textSecondary, surface) < 4.5) {
        textSecondary = isDark
            ? const Color(0xFFD4D4D8)
            : const Color(0xFF3F3F46);
      }
    }

    final defaultBlur = switch (designStyle) {
      PrisvaDesignStyle.liquidGlass => 22.0,
      PrisvaDesignStyle.oledCinema => 0.0,
      PrisvaDesignStyle.editorialMinimal => 0.0,
      PrisvaDesignStyle.material3 => 0.0,
      PrisvaDesignStyle.neonDepth => 18.0,
    };
    final effectiveBlur = (glassBlurOverride ?? defaultBlur).clamp(0.0, 24.0);
    final effectiveOpacity = (glassOpacityOverride ?? (isDark ? 0.16 : 0.42))
        .clamp(0.08, 0.85);
    final hasRim =
        designStyle == PrisvaDesignStyle.liquidGlass ||
        designStyle == PrisvaDesignStyle.neonDepth;
    final hasGlow = designStyle == PrisvaDesignStyle.neonDepth;

    final baseTextTheme = TextStyle(
      color: textPrimary,
      fontFamily: 'Inter',
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final radiusScale =
        (designStyle == PrisvaDesignStyle.editorialMinimal
                ? 0.72
                : cardRadiusScale)
            .clamp(0.5, 1.5);

    return PrisvaTokens(
      brightness: brightness,
      mood: mood,
      designStyle: designStyle,
      canvas: canvas,
      surface: surface,
      surfaceLow: surfaceLow,
      surfaceElevated: surfaceElevated,
      borderHairline: hasGlow
          ? accentPrimary.withValues(alpha: isDark ? 0.42 : 0.28)
          : (isDark ? const Color(0xFF2C2C2E) : const Color(0x1A000000)),
      glassFill: isDark
          ? surfaceElevated.withValues(alpha: effectiveOpacity)
          : Colors.white.withValues(alpha: effectiveOpacity.clamp(0.32, 0.85)),
      glassRimTopLeft: hasGlow
          ? accentPrimary.withValues(alpha: 0.65)
          : (isDark
                ? Colors.white.withValues(alpha: 0.50)
                : Colors.white.withValues(alpha: 0.96)),
      glassRimBottomRight: hasGlow
          ? accentSecondary.withValues(alpha: 0.20)
          : (isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.12)),
      glassBlurSigma: effectiveBlur,
      glassOpacity: effectiveOpacity,
      hasGlassRim: hasRim,
      hasAccentBorderGlow: hasGlow,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: textMuted,
      accentPrimary: accentPrimary,
      onAccent: onAccent,
      accentSecondary: accentSecondary,
      success: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
      warning: isDark ? const Color(0xFFE5B85C) : const Color(0xFF9A5B00),
      danger: isDark ? const Color(0xFFFB7185) : const Color(0xFFBE123C),
      scrimTop: const Color(0x9908080A),
      scrimBottom: canvas,
      heroTextPrimary: const Color(0xFFF5F5F7),
      heroTextSecondary: const Color(0xFFD4D4D8),
      radiusSm: 8.0 * radiusScale,
      radiusCard: 14.0 * radiusScale,
      radiusSheet: 20.0,
      radiusHero: 24.0,
      radiusPill: 999.0,
      gutterXs: 4.0,
      gutterSm: 8.0,
      gutterMd: 12.0,
      gutterLg: 16.0,
      gutterXl: 24.0,
      displayHero: baseTextTheme.copyWith(
        fontSize: 28,
        height: 34 / 28,
        letterSpacing: -0.6,
        fontWeight: FontWeight.w700,
      ),
      titleSection: baseTextTheme.copyWith(
        fontSize: 20,
        height: 26 / 20,
        letterSpacing: -0.4,
        fontWeight: FontWeight.w700,
      ),
      titleCard: baseTextTheme.copyWith(
        fontSize: 15,
        height: 20 / 15,
        letterSpacing: -0.2,
        fontWeight: FontWeight.w600,
      ),
      bodyPrimary: baseTextTheme.copyWith(
        fontSize: 15,
        height: 22 / 15,
        letterSpacing: 0.0,
        fontWeight: FontWeight.w400,
      ),
      metaLabel: baseTextTheme.copyWith(
        fontSize: 13,
        height: 18 / 13,
        letterSpacing: 0.0,
        fontWeight: FontWeight.w500,
        color: textSecondary,
      ),
      badgeMicro: baseTextTheme.copyWith(
        fontSize: 11.5,
        height: 14 / 11.5,
        letterSpacing: 0.3,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  /// Converts tokens into a full Material [ThemeData] for [AnimatedTheme].
  ThemeData toThemeData() {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: accentPrimary,
      onPrimary: onAccent,
      secondary: accentSecondary,
      onSecondary: onAccent,
      error: danger,
      onError: onAccent,
      surface: surface,
      onSurface: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: canvas,
      colorScheme: scheme,
      dividerColor: borderHairline,
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: titleSection.copyWith(fontSize: 17, height: 22 / 17),
      ),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(CupertinoIcons.chevron_back, size: 22),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: metaLabel.copyWith(color: textMuted),
        labelStyle: metaLabel.copyWith(color: textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          borderSide: BorderSide(color: borderHairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          borderSide: BorderSide(color: borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          borderSide: BorderSide(color: accentPrimary, width: 1.5),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return isDark ? const Color(0xFFE5E5EA) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return success;
          }
          return isDark ? const Color(0xFF39393D) : const Color(0xFFD1D1D6);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accentPrimary,
        inactiveTrackColor: borderHairline,
        thumbColor: Colors.white,
        trackHeight: 3,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surfaceElevated,
        contentTextStyle: metaLabel.copyWith(color: textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPill),
          side: BorderSide(color: borderHairline),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceElevated,
        surfaceTintColor: Colors.transparent,
      ),
      extensions: [this],
    );
  }

  @override
  PrisvaTokens copyWith({
    Brightness? brightness,
    PrisvaMood? mood,
    PrisvaDesignStyle? designStyle,
    Color? canvas,
    Color? surface,
    Color? surfaceLow,
    Color? surfaceElevated,
    Color? borderHairline,
    Color? glassFill,
    Color? glassRimTopLeft,
    Color? glassRimBottomRight,
    double? glassBlurSigma,
    double? glassOpacity,
    bool? hasGlassRim,
    bool? hasAccentBorderGlow,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accentPrimary,
    Color? onAccent,
    Color? accentSecondary,
    Color? success,
    Color? warning,
    Color? danger,
    Color? scrimTop,
    Color? scrimBottom,
    Color? heroTextPrimary,
    Color? heroTextSecondary,
  }) {
    return PrisvaTokens(
      brightness: brightness ?? this.brightness,
      mood: mood ?? this.mood,
      designStyle: designStyle ?? this.designStyle,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      borderHairline: borderHairline ?? this.borderHairline,
      glassFill: glassFill ?? this.glassFill,
      glassRimTopLeft: glassRimTopLeft ?? this.glassRimTopLeft,
      glassRimBottomRight: glassRimBottomRight ?? this.glassRimBottomRight,
      glassBlurSigma: glassBlurSigma ?? this.glassBlurSigma,
      glassOpacity: glassOpacity ?? this.glassOpacity,
      hasGlassRim: hasGlassRim ?? this.hasGlassRim,
      hasAccentBorderGlow: hasAccentBorderGlow ?? this.hasAccentBorderGlow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      onAccent: onAccent ?? this.onAccent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      scrimTop: scrimTop ?? this.scrimTop,
      scrimBottom: scrimBottom ?? this.scrimBottom,
      heroTextPrimary: heroTextPrimary ?? this.heroTextPrimary,
      heroTextSecondary: heroTextSecondary ?? this.heroTextSecondary,
      radiusSm: radiusSm,
      radiusCard: radiusCard,
      radiusSheet: radiusSheet,
      radiusHero: radiusHero,
      radiusPill: radiusPill,
      gutterXs: gutterXs,
      gutterSm: gutterSm,
      gutterMd: gutterMd,
      gutterLg: gutterLg,
      gutterXl: gutterXl,
      displayHero: displayHero,
      titleSection: titleSection,
      titleCard: titleCard,
      bodyPrimary: bodyPrimary,
      metaLabel: metaLabel,
      badgeMicro: badgeMicro,
    );
  }

  @override
  PrisvaTokens lerp(ThemeExtension<PrisvaTokens>? other, double t) {
    if (other is! PrisvaTokens) return this;
    return PrisvaTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      mood: t < 0.5 ? mood : other.mood,
      designStyle: t < 0.5 ? designStyle : other.designStyle,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceLow: Color.lerp(surfaceLow, other.surfaceLow, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassRimTopLeft: Color.lerp(glassRimTopLeft, other.glassRimTopLeft, t)!,
      glassRimBottomRight: Color.lerp(
        glassRimBottomRight,
        other.glassRimBottomRight,
        t,
      )!,
      glassBlurSigma: lerpDouble(glassBlurSigma, other.glassBlurSigma, t)!,
      glassOpacity: lerpDouble(glassOpacity, other.glassOpacity, t)!,
      hasGlassRim: t < 0.5 ? hasGlassRim : other.hasGlassRim,
      hasAccentBorderGlow: t < 0.5
          ? hasAccentBorderGlow
          : other.hasAccentBorderGlow,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      scrimTop: Color.lerp(scrimTop, other.scrimTop, t)!,
      scrimBottom: Color.lerp(scrimBottom, other.scrimBottom, t)!,
      heroTextPrimary: Color.lerp(heroTextPrimary, other.heroTextPrimary, t)!,
      heroTextSecondary: Color.lerp(
        heroTextSecondary,
        other.heroTextSecondary,
        t,
      )!,
      radiusSm: lerpDouble(radiusSm, other.radiusSm, t)!,
      radiusCard: lerpDouble(radiusCard, other.radiusCard, t)!,
      radiusSheet: lerpDouble(radiusSheet, other.radiusSheet, t)!,
      radiusHero: lerpDouble(radiusHero, other.radiusHero, t)!,
      radiusPill: lerpDouble(radiusPill, other.radiusPill, t)!,
      gutterXs: lerpDouble(gutterXs, other.gutterXs, t)!,
      gutterSm: lerpDouble(gutterSm, other.gutterSm, t)!,
      gutterMd: lerpDouble(gutterMd, other.gutterMd, t)!,
      gutterLg: lerpDouble(gutterLg, other.gutterLg, t)!,
      gutterXl: lerpDouble(gutterXl, other.gutterXl, t)!,
      displayHero: TextStyle.lerp(displayHero, other.displayHero, t)!,
      titleSection: TextStyle.lerp(titleSection, other.titleSection, t)!,
      titleCard: TextStyle.lerp(titleCard, other.titleCard, t)!,
      bodyPrimary: TextStyle.lerp(bodyPrimary, other.bodyPrimary, t)!,
      metaLabel: TextStyle.lerp(metaLabel, other.metaLabel, t)!,
      badgeMicro: TextStyle.lerp(badgeMicro, other.badgeMicro, t)!,
    );
  }
}

/// Concise helper to read [PrisvaTokens] from any widget [BuildContext].
extension PrisvaThemeX on BuildContext {
  PrisvaTokens get tokens => Theme.of(this).extension<PrisvaTokens>()!;
}
