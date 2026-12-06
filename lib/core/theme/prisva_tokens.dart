import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Curated non-blue luxury color moods inspired by Apple Liquid Glass & MUBI.
enum PrisvaMood {
  platinum('Liquid Platinum', Color(0xFFEBEBF5), Color(0xFF2C2C2E)),
  bronze('Champagne Bronze', Color(0xFFC89D54), Color(0xFF8C6220)),
  emerald('Obsidian Emerald', Color(0xFF34D399), Color(0xFF047857)),
  crimson('Velvet Crimson', Color(0xFFFF375F), Color(0xFFC81E45));

  const PrisvaMood(this.label, this.darkSwatch, this.lightSwatch);

  final String label;
  final Color darkSwatch;
  final Color lightSwatch;
}

/// Complete W3C-inspired semantic design token contract for Prisva.
@immutable
class PrisvaTokens extends ThemeExtension<PrisvaTokens> {
  const PrisvaTokens({
    required this.brightness,
    required this.mood,
    required this.canvas,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceElevated,
    required this.borderHairline,
    required this.glassFill,
    required this.glassRimTopLeft,
    required this.glassRimBottomRight,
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
  final Color canvas;
  final Color surface;
  final Color surfaceLow;
  final Color surfaceElevated;
  final Color borderHairline;
  final Color glassFill;
  final Color glassRimTopLeft;
  final Color glassRimBottomRight;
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

  /// Builds a contrast-verified token set for [brightness] and [mood].
  factory PrisvaTokens.resolve({
    required Brightness brightness,
    required PrisvaMood mood,
  }) {
    final isDark = brightness == Brightness.dark;

    final Color canvas;
    final Color surface;
    final Color surfaceLow;
    final Color surfaceElevated;
    final Color textPrimary;
    final Color textSecondary;
    final Color textMuted;
    final Color accentPrimary;
    final Color onAccent;
    final Color accentSecondary;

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
      }
    }

    final baseTextTheme = TextStyle(
      color: textPrimary,
      fontFamily: 'Inter',
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return PrisvaTokens(
      brightness: brightness,
      mood: mood,
      canvas: canvas,
      surface: surface,
      surfaceLow: surfaceLow,
      surfaceElevated: surfaceElevated,
      borderHairline: isDark
          ? const Color(0xFF2C2C2E)
          : const Color(0x1A000000),
      glassFill: isDark
          ? surfaceElevated.withValues(alpha: 0.72)
          : const Color(0xDCFFFFFF),
      glassRimTopLeft: isDark
          ? Colors.white.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.96),
      glassRimBottomRight: isDark
          ? Colors.white.withValues(alpha: 0.05)
          : Colors.black.withValues(alpha: 0.12),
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
      radiusSm: 8.0,
      radiusCard: 14.0,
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
    Color? canvas,
    Color? surface,
    Color? surfaceLow,
    Color? surfaceElevated,
    Color? borderHairline,
    Color? glassFill,
    Color? glassRimTopLeft,
    Color? glassRimBottomRight,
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
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      borderHairline: borderHairline ?? this.borderHairline,
      glassFill: glassFill ?? this.glassFill,
      glassRimTopLeft: glassRimTopLeft ?? this.glassRimTopLeft,
      glassRimBottomRight: glassRimBottomRight ?? this.glassRimBottomRight,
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
