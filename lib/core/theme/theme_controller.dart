import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';

/// SharedPreferences provider overridden at app boot or inside tests.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

@immutable
class SavedCustomTheme {
  const SavedCustomTheme({
    required this.id,
    required this.name,
    required this.designStyle,
    required this.oledTrueBlack,
    this.accentArgb,
    this.secondaryArgb,
    this.canvasArgb,
    this.surfaceArgb,
    this.glassBlurSigma,
    this.glassOpacity,
  });

  final String id;
  final String name;
  final PrisvaDesignStyle designStyle;
  final bool oledTrueBlack;
  final int? accentArgb;
  final int? secondaryArgb;
  final int? canvasArgb;
  final int? surfaceArgb;
  final double? glassBlurSigma;
  final double? glassOpacity;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'designStyle': designStyle.name,
    'oledTrueBlack': oledTrueBlack,
    if (accentArgb != null) 'accentArgb': accentArgb,
    if (secondaryArgb != null) 'secondaryArgb': secondaryArgb,
    if (canvasArgb != null) 'canvasArgb': canvasArgb,
    if (surfaceArgb != null) 'surfaceArgb': surfaceArgb,
    if (glassBlurSigma != null) 'glassBlurSigma': glassBlurSigma,
    if (glassOpacity != null) 'glassOpacity': glassOpacity,
  };

  static SavedCustomTheme? fromJson(Map<String, dynamic> map) {
    final name = (map['name'] ?? '').toString().trim();
    if (name.isEmpty) return null;
    final id = (map['id'] ?? 'theme-${DateTime.now().millisecondsSinceEpoch}')
        .toString();
    final styleName = (map['designStyle'] ?? '').toString();
    final style = PrisvaDesignStyle.values.firstWhere(
      (s) => s.name == styleName,
      orElse: () => PrisvaDesignStyle.liquidGlass,
    );
    return SavedCustomTheme(
      id: id,
      name: name,
      designStyle: style,
      oledTrueBlack: (map['oledTrueBlack'] as bool?) ?? false,
      accentArgb: (map['accentArgb'] as num?)?.toInt(),
      secondaryArgb: (map['secondaryArgb'] as num?)?.toInt(),
      canvasArgb: (map['canvasArgb'] as num?)?.toInt(),
      surfaceArgb: (map['surfaceArgb'] as num?)?.toInt(),
      glassBlurSigma: (map['glassBlurSigma'] as num?)?.toDouble(),
      glassOpacity: (map['glassOpacity'] as num?)?.toDouble(),
    );
  }
}

@immutable
class PrisvaThemeState {
  const PrisvaThemeState({
    this.themeMode = ThemeMode.dark,
    this.mood = PrisvaMood.platinum,
    this.designStyle = PrisvaDesignStyle.liquidGlass,
    this.oledTrueBlack = false,
    this.useCustomColor = false,
    this.customAccentArgb,
    this.customSecondaryArgb,
    this.customCanvasArgb,
    this.customSurfaceArgb,
    this.ambientGlow = true,
    this.usePosterAmbientColor = true,
    this.reduceTransparency = false,
    this.glassBlurSigma,
    this.glassOpacity,
    this.cardRadiusPreset = PrisvaCardRadiusPreset.standard,
    this.cardSizePreset = PrisvaCardSizePreset.balanced,
    this.heroStyle = PrisvaHeroStyle.framedCarousel,
    this.heroHeightMode = PrisvaHeroHeightMode.standard,
    this.categoryBarPosition = PrisvaCategoryBarPosition.topHeader,
    this.heroPreviewMode = PrisvaHeroPreviewMode.wifiOnly,
    this.bottomNavStyle = PrisvaBottomNavStyle.liquidCapsule,
    this.navSearchPlacement = PrisvaNavSearchPlacement.detachedCircle,
    this.navLabelMode = PrisvaNavLabelMode.always,
    this.navScrollBehavior = PrisvaNavScrollBehavior.minimize,
    this.navTabOrder = const ['home', 'discover', 'library', 'offline'],
    this.hiddenNavTabs = const <String>{},
    this.enable3dEffects = true,
    this.enableHeroTransitions = true,
    this.savedThemes = const [],
    this.autoPlayNext = true,
    this.crossfadeAudio = false,
    this.audioQuality = 'High',
  });

  final ThemeMode themeMode;
  final PrisvaMood mood;
  final PrisvaDesignStyle designStyle;
  final bool oledTrueBlack;
  final bool useCustomColor;
  final int? customAccentArgb;
  final int? customSecondaryArgb;
  final int? customCanvasArgb;
  final int? customSurfaceArgb;
  final bool ambientGlow;
  final bool usePosterAmbientColor;
  final bool reduceTransparency;
  final double? glassBlurSigma;
  final double? glassOpacity;
  final PrisvaCardRadiusPreset cardRadiusPreset;
  final PrisvaCardSizePreset cardSizePreset;
  final PrisvaHeroStyle heroStyle;
  final PrisvaHeroHeightMode heroHeightMode;
  final PrisvaCategoryBarPosition categoryBarPosition;
  final PrisvaHeroPreviewMode heroPreviewMode;
  final PrisvaBottomNavStyle bottomNavStyle;
  final PrisvaNavSearchPlacement navSearchPlacement;
  final PrisvaNavLabelMode navLabelMode;
  final PrisvaNavScrollBehavior navScrollBehavior;
  final List<String> navTabOrder;
  final Set<String> hiddenNavTabs;
  final bool enable3dEffects;
  final bool enableHeroTransitions;
  final List<SavedCustomTheme> savedThemes;
  final bool autoPlayNext;
  final bool crossfadeAudio;
  final String audioQuality;

  Color? get customAccentColor => useCustomColor && customAccentArgb != null
      ? Color(customAccentArgb!)
      : null;
  Color? get customSecondaryColor =>
      useCustomColor && customSecondaryArgb != null
      ? Color(customSecondaryArgb!)
      : null;
  Color? get customCanvasColor => useCustomColor && customCanvasArgb != null
      ? Color(customCanvasArgb!)
      : null;
  Color? get customSurfaceColor => useCustomColor && customSurfaceArgb != null
      ? Color(customSurfaceArgb!)
      : null;

  PrisvaTokens resolveTokens(Brightness brightness) => PrisvaTokens.resolve(
    brightness: brightness,
    mood: mood,
    designStyle: designStyle,
    oledTrueBlack: oledTrueBlack,
    customAccentColor: customAccentColor,
    customSecondaryColor: customSecondaryColor,
    customCanvasColor: customCanvasColor,
    customSurfaceColor: customSurfaceColor,
    glassBlurOverride: glassBlurSigma,
    glassOpacityOverride: glassOpacity,
    cardRadiusScale: cardRadiusPreset.scale,
  );

  PrisvaThemeState copyWith({
    ThemeMode? themeMode,
    PrisvaMood? mood,
    PrisvaDesignStyle? designStyle,
    bool? oledTrueBlack,
    bool? useCustomColor,
    int? customAccentArgb,
    bool clearCustomAccent = false,
    int? customSecondaryArgb,
    bool clearCustomSecondary = false,
    int? customCanvasArgb,
    bool clearCustomCanvas = false,
    int? customSurfaceArgb,
    bool clearCustomSurface = false,
    bool? ambientGlow,
    bool? usePosterAmbientColor,
    bool? reduceTransparency,
    double? glassBlurSigma,
    bool clearGlassBlur = false,
    double? glassOpacity,
    bool clearGlassOpacity = false,
    PrisvaCardRadiusPreset? cardRadiusPreset,
    PrisvaCardSizePreset? cardSizePreset,
    PrisvaHeroStyle? heroStyle,
    PrisvaHeroHeightMode? heroHeightMode,
    PrisvaCategoryBarPosition? categoryBarPosition,
    PrisvaHeroPreviewMode? heroPreviewMode,
    PrisvaBottomNavStyle? bottomNavStyle,
    PrisvaNavSearchPlacement? navSearchPlacement,
    PrisvaNavLabelMode? navLabelMode,
    PrisvaNavScrollBehavior? navScrollBehavior,
    List<String>? navTabOrder,
    Set<String>? hiddenNavTabs,
    bool? enable3dEffects,
    bool? enableHeroTransitions,
    List<SavedCustomTheme>? savedThemes,
    bool? autoPlayNext,
    bool? crossfadeAudio,
    String? audioQuality,
  }) {
    return PrisvaThemeState(
      themeMode: themeMode ?? this.themeMode,
      mood: mood ?? this.mood,
      designStyle: designStyle ?? this.designStyle,
      oledTrueBlack: oledTrueBlack ?? this.oledTrueBlack,
      useCustomColor: useCustomColor ?? this.useCustomColor,
      customAccentArgb: clearCustomAccent
          ? null
          : (customAccentArgb ?? this.customAccentArgb),
      customSecondaryArgb: clearCustomSecondary
          ? null
          : (customSecondaryArgb ?? this.customSecondaryArgb),
      customCanvasArgb: clearCustomCanvas
          ? null
          : (customCanvasArgb ?? this.customCanvasArgb),
      customSurfaceArgb: clearCustomSurface
          ? null
          : (customSurfaceArgb ?? this.customSurfaceArgb),
      ambientGlow: ambientGlow ?? this.ambientGlow,
      usePosterAmbientColor:
          usePosterAmbientColor ?? this.usePosterAmbientColor,
      reduceTransparency: reduceTransparency ?? this.reduceTransparency,
      glassBlurSigma: clearGlassBlur
          ? null
          : (glassBlurSigma ?? this.glassBlurSigma),
      glassOpacity: clearGlassOpacity
          ? null
          : (glassOpacity ?? this.glassOpacity),
      cardRadiusPreset: cardRadiusPreset ?? this.cardRadiusPreset,
      cardSizePreset: cardSizePreset ?? this.cardSizePreset,
      heroStyle: heroStyle ?? this.heroStyle,
      heroHeightMode: heroHeightMode ?? this.heroHeightMode,
      categoryBarPosition: categoryBarPosition ?? this.categoryBarPosition,
      heroPreviewMode: heroPreviewMode ?? this.heroPreviewMode,
      bottomNavStyle: bottomNavStyle ?? this.bottomNavStyle,
      navSearchPlacement: navSearchPlacement ?? this.navSearchPlacement,
      navLabelMode: navLabelMode ?? this.navLabelMode,
      navScrollBehavior: navScrollBehavior ?? this.navScrollBehavior,
      navTabOrder: navTabOrder ?? this.navTabOrder,
      hiddenNavTabs: hiddenNavTabs ?? this.hiddenNavTabs,
      enable3dEffects: enable3dEffects ?? this.enable3dEffects,
      enableHeroTransitions:
          enableHeroTransitions ?? this.enableHeroTransitions,
      savedThemes: savedThemes ?? this.savedThemes,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      crossfadeAudio: crossfadeAudio ?? this.crossfadeAudio,
      audioQuality: audioQuality ?? this.audioQuality,
    );
  }
}

/// Persisted dynamic theme, universal color, design style, and layout controller.
class ThemeController extends Notifier<PrisvaThemeState> {
  static const _modeKey = 'prisva_theme_mode';
  static const _moodKey = 'prisva_theme_mood';
  static const _designStyleKey = 'prisva_design_style';
  static const _oledKey = 'prisva_oled_black';
  static const _useCustomKey = 'prisva_use_custom_color';
  static const _accentKey = 'prisva_custom_accent_argb';
  static const _secondaryKey = 'prisva_custom_secondary_argb';
  static const _canvasKey = 'prisva_custom_canvas_argb';
  static const _surfaceKey = 'prisva_custom_surface_argb';
  static const _glowKey = 'prisva_ambient_glow';
  static const _posterGlowKey = 'prisva_poster_ambient_glow';
  static const _transparencyKey = 'prisva_reduce_transparency';
  static const _blurKey = 'prisva_glass_blur_sigma';
  static const _opacityKey = 'prisva_glass_opacity';
  static const _radiusKey = 'prisva_card_radius_preset';
  static const _cardSizeKey = 'prisva_card_size_preset';
  static const _heroStyleKey = 'prisva_hero_style';
  static const _heroHeightKey = 'prisva_hero_height_mode';
  static const _catBarPosKey = 'prisva_category_bar_pos';
  static const _heroPreviewKey = 'prisva_hero_preview_mode';
  static const _navStyleKey = 'prisva_bottom_nav_style';
  static const _navSearchKey = 'prisva_nav_search_place';
  static const _navLabelKey = 'prisva_nav_label_mode';
  static const _navScrollKey = 'prisva_nav_scroll_behavior';
  static const _navOrderKey = 'prisva_nav_tab_order';
  static const _navHiddenKey = 'prisva_nav_hidden_tabs';
  static const _enable3dKey = 'prisva_enable_3d_effects';
  static const _enableHeroKey = 'prisva_enable_hero_transitions';
  static const _savedThemesKey = 'prisva_saved_custom_themes_v1';
  static const _autoPlayKey = 'prisva_auto_play_next';
  static const _crossfadeKey = 'prisva_crossfade_audio';
  static const _qualityKey = 'prisva_audio_quality';

  static T _enumByName<T extends Enum>(
    List<T> values,
    String? raw,
    T fallback,
  ) {
    if (raw == null) return fallback;
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return fallback;
  }

  @override
  PrisvaThemeState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final savedRaw = prefs.getString(_savedThemesKey);
    final saved = <SavedCustomTheme>[];
    if (savedRaw != null && savedRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedRaw);
        if (decoded is List) {
          for (final entry in decoded.whereType<Map<String, dynamic>>()) {
            final parsed = SavedCustomTheme.fromJson(entry);
            if (parsed != null) saved.add(parsed);
          }
        }
      } catch (_) {}
    }

    final rawOrder = prefs.getStringList(_navOrderKey);
    const defaultOrder = ['home', 'discover', 'library', 'offline'];
    final order = (rawOrder != null && rawOrder.length == 4)
        ? rawOrder
        : defaultOrder;
    final hidden = (prefs.getStringList(_navHiddenKey) ?? const <String>[])
        .where((id) => id != 'home')
        .toSet();

    return PrisvaThemeState(
      themeMode: _enumByName(
        ThemeMode.values,
        prefs.getString(_modeKey),
        ThemeMode.dark,
      ),
      mood: _enumByName(
        PrisvaMood.values,
        prefs.getString(_moodKey),
        PrisvaMood.platinum,
      ),
      designStyle: _enumByName(
        PrisvaDesignStyle.values,
        prefs.getString(_designStyleKey),
        PrisvaDesignStyle.liquidGlass,
      ),
      oledTrueBlack: prefs.getBool(_oledKey) ?? false,
      useCustomColor: prefs.getBool(_useCustomKey) ?? false,
      customAccentArgb: prefs.getInt(_accentKey),
      customSecondaryArgb: prefs.getInt(_secondaryKey),
      customCanvasArgb: prefs.getInt(_canvasKey),
      customSurfaceArgb: prefs.getInt(_surfaceKey),
      ambientGlow: prefs.getBool(_glowKey) ?? true,
      usePosterAmbientColor: prefs.getBool(_posterGlowKey) ?? true,
      reduceTransparency: prefs.getBool(_transparencyKey) ?? false,
      glassBlurSigma: prefs.getDouble(_blurKey),
      glassOpacity: prefs.getDouble(_opacityKey),
      cardRadiusPreset: _enumByName(
        PrisvaCardRadiusPreset.values,
        prefs.getString(_radiusKey),
        PrisvaCardRadiusPreset.standard,
      ),
      cardSizePreset: _enumByName(
        PrisvaCardSizePreset.values,
        prefs.getString(_cardSizeKey),
        PrisvaCardSizePreset.balanced,
      ),
      heroStyle: _enumByName(
        PrisvaHeroStyle.values,
        prefs.getString(_heroStyleKey),
        PrisvaHeroStyle.framedCarousel,
      ),
      heroHeightMode: _enumByName(
        PrisvaHeroHeightMode.values,
        prefs.getString(_heroHeightKey),
        PrisvaHeroHeightMode.standard,
      ),
      categoryBarPosition: _enumByName(
        PrisvaCategoryBarPosition.values,
        prefs.getString(_catBarPosKey),
        PrisvaCategoryBarPosition.topHeader,
      ),
      heroPreviewMode: _enumByName(
        PrisvaHeroPreviewMode.values,
        prefs.getString(_heroPreviewKey),
        PrisvaHeroPreviewMode.wifiOnly,
      ),
      bottomNavStyle: _enumByName(
        PrisvaBottomNavStyle.values,
        prefs.getString(_navStyleKey),
        PrisvaBottomNavStyle.liquidCapsule,
      ),
      navSearchPlacement: _enumByName(
        PrisvaNavSearchPlacement.values,
        prefs.getString(_navSearchKey),
        PrisvaNavSearchPlacement.detachedCircle,
      ),
      navLabelMode: _enumByName(
        PrisvaNavLabelMode.values,
        prefs.getString(_navLabelKey),
        PrisvaNavLabelMode.always,
      ),
      navScrollBehavior: _enumByName(
        PrisvaNavScrollBehavior.values,
        prefs.getString(_navScrollKey),
        PrisvaNavScrollBehavior.minimize,
      ),
      navTabOrder: order,
      hiddenNavTabs: hidden,
      enable3dEffects: prefs.getBool(_enable3dKey) ?? true,
      enableHeroTransitions: prefs.getBool(_enableHeroKey) ?? true,
      savedThemes: saved,
      autoPlayNext: prefs.getBool(_autoPlayKey) ?? true,
      crossfadeAudio: prefs.getBool(_crossfadeKey) ?? false,
      audioQuality: prefs.getString(_qualityKey) ?? 'High',
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    PrisvaLogger.log('Theme', 'ThemeMode -> ${mode.name}');
    await ref.read(sharedPreferencesProvider).setString(_modeKey, mode.name);
  }

  Future<void> setMood(PrisvaMood mood) async {
    state = state.copyWith(mood: mood, useCustomColor: false);
    PrisvaLogger.log('Theme', 'Mood -> ${mood.name}');
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_moodKey, mood.name);
    await prefs.setBool(_useCustomKey, false);
  }

  Future<void> setDesignStyle(PrisvaDesignStyle style) async {
    state = state.copyWith(
      designStyle: style,
      clearGlassBlur: true,
      clearGlassOpacity: true,
    );
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_designStyleKey, style.name);
    await prefs.remove(_blurKey);
    await prefs.remove(_opacityKey);
  }

  Future<void> setOledTrueBlack(bool enabled) async {
    state = state.copyWith(oledTrueBlack: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_oledKey, enabled);
  }

  Future<void> setCustomColors({
    Color? accent,
    Color? secondary,
    Color? canvas,
    Color? surface,
    bool enableCustom = true,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    state = state.copyWith(
      useCustomColor: enableCustom,
      customAccentArgb: accent?.toARGB32(),
      customSecondaryArgb: secondary?.toARGB32(),
      customCanvasArgb: canvas?.toARGB32(),
      customSurfaceArgb: surface?.toARGB32(),
    );
    await prefs.setBool(_useCustomKey, enableCustom);
    if (accent != null) await prefs.setInt(_accentKey, accent.toARGB32());
    if (secondary != null) {
      await prefs.setInt(_secondaryKey, secondary.toARGB32());
    }
    if (canvas != null) await prefs.setInt(_canvasKey, canvas.toARGB32());
    if (surface != null) await prefs.setInt(_surfaceKey, surface.toARGB32());
  }

  Future<void> clearCustomColors() async {
    final prefs = ref.read(sharedPreferencesProvider);
    state = state.copyWith(
      useCustomColor: false,
      clearCustomAccent: true,
      clearCustomSecondary: true,
      clearCustomCanvas: true,
      clearCustomSurface: true,
    );
    await prefs.setBool(_useCustomKey, false);
    await prefs.remove(_accentKey);
    await prefs.remove(_secondaryKey);
    await prefs.remove(_canvasKey);
    await prefs.remove(_surfaceKey);
  }

  Future<void> saveCurrentThemeAs(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final entry = SavedCustomTheme(
      id: 'theme-${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      designStyle: state.designStyle,
      oledTrueBlack: state.oledTrueBlack,
      accentArgb: state.useCustomColor
          ? state.customAccentArgb
          : state.resolveTokens(Brightness.dark).accentPrimary.toARGB32(),
      secondaryArgb: state.useCustomColor ? state.customSecondaryArgb : null,
      canvasArgb: state.useCustomColor ? state.customCanvasArgb : null,
      surfaceArgb: state.useCustomColor ? state.customSurfaceArgb : null,
      glassBlurSigma: state.glassBlurSigma,
      glassOpacity: state.glassOpacity,
    );
    final next = [entry, ...state.savedThemes].take(12).toList();
    state = state.copyWith(savedThemes: next);
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          _savedThemesKey,
          jsonEncode(next.map((e) => e.toJson()).toList()),
        );
  }

  Future<void> applySavedTheme(SavedCustomTheme theme) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final hasCustom =
        theme.accentArgb != null ||
        theme.secondaryArgb != null ||
        theme.canvasArgb != null ||
        theme.surfaceArgb != null;
    state = state.copyWith(
      designStyle: theme.designStyle,
      oledTrueBlack: theme.oledTrueBlack,
      useCustomColor: hasCustom,
      customAccentArgb: theme.accentArgb,
      clearCustomAccent: theme.accentArgb == null,
      customSecondaryArgb: theme.secondaryArgb,
      clearCustomSecondary: theme.secondaryArgb == null,
      customCanvasArgb: theme.canvasArgb,
      clearCustomCanvas: theme.canvasArgb == null,
      customSurfaceArgb: theme.surfaceArgb,
      clearCustomSurface: theme.surfaceArgb == null,
      glassBlurSigma: theme.glassBlurSigma,
      clearGlassBlur: theme.glassBlurSigma == null,
      glassOpacity: theme.glassOpacity,
      clearGlassOpacity: theme.glassOpacity == null,
    );
    await prefs.setString(_designStyleKey, theme.designStyle.name);
    await prefs.setBool(_oledKey, theme.oledTrueBlack);
    await prefs.setBool(_useCustomKey, hasCustom);
  }

  Future<void> deleteSavedTheme(String id) async {
    final next = state.savedThemes.where((t) => t.id != id).toList();
    state = state.copyWith(savedThemes: next);
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          _savedThemesKey,
          jsonEncode(next.map((e) => e.toJson()).toList()),
        );
  }

  String exportCurrentThemeJson() {
    final tokens = state.resolveTokens(Brightness.dark);
    return jsonEncode({
      'name': state.useCustomColor ? 'Custom Prisva Theme' : state.mood.label,
      'designStyle': state.designStyle.name,
      'oledTrueBlack': state.oledTrueBlack,
      'accentArgb': (state.customAccentColor ?? tokens.accentPrimary)
          .toARGB32(),
      'secondaryArgb': (state.customSecondaryColor ?? tokens.accentSecondary)
          .toARGB32(),
      if (state.customCanvasArgb != null) 'canvasArgb': state.customCanvasArgb,
      if (state.customSurfaceArgb != null)
        'surfaceArgb': state.customSurfaceArgb,
      if (state.glassBlurSigma != null) 'glassBlurSigma': state.glassBlurSigma,
      if (state.glassOpacity != null) 'glassOpacity': state.glassOpacity,
    });
  }

  Future<bool> importThemeJson(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is! Map<String, dynamic>) return false;
      final parsed = SavedCustomTheme.fromJson(decoded);
      if (parsed == null) return false;
      await applySavedTheme(parsed);
      await saveCurrentThemeAs(parsed.name);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> applyStudioPreset(String presetId) async {
    switch (presetId) {
      case 'signature':
        await clearCustomColors();
        await setDesignStyle(PrisvaDesignStyle.liquidGlass);
        await setMood(PrisvaMood.platinum);
        await setOledTrueBlack(false);
        await setCategoryBarPosition(PrisvaCategoryBarPosition.topHeader);
        await setHeroStyle(PrisvaHeroStyle.framedCarousel);
        await setCardSizePreset(PrisvaCardSizePreset.balanced);
        await setBottomNavStyle(PrisvaBottomNavStyle.liquidCapsule);
      case 'dribbble_cinema':
        await clearCustomColors();
        await setDesignStyle(PrisvaDesignStyle.neonDepth);
        await setMood(PrisvaMood.crimson);
        await setOledTrueBlack(false);
        await setCategoryBarPosition(PrisvaCategoryBarPosition.topHeader);
        await setHeroStyle(PrisvaHeroStyle.framedCarousel);
        await setCardSizePreset(PrisvaCardSizePreset.largeCinema);
        await setBottomNavStyle(PrisvaBottomNavStyle.floatingDots);
      case 'oled_minimal':
        await clearCustomColors();
        await setDesignStyle(PrisvaDesignStyle.oledCinema);
        await setMood(PrisvaMood.cyan);
        await setOledTrueBlack(true);
        await setCategoryBarPosition(PrisvaCategoryBarPosition.belowHero);
        await setHeroStyle(PrisvaHeroStyle.compactBanner);
        await setCardSizePreset(PrisvaCardSizePreset.compact);
        await setBottomNavStyle(PrisvaBottomNavStyle.classicDocked);
      case 'apple_editorial':
        await clearCustomColors();
        await setDesignStyle(PrisvaDesignStyle.editorialMinimal);
        await setMood(PrisvaMood.bronze);
        await setOledTrueBlack(false);
        await setCategoryBarPosition(PrisvaCategoryBarPosition.belowHero);
        await setHeroStyle(PrisvaHeroStyle.fullBleed);
        await setCardSizePreset(PrisvaCardSizePreset.balanced);
        await setBottomNavStyle(PrisvaBottomNavStyle.m3Expressive);
    }
  }

  Future<void> setAmbientGlow(bool enabled) async {
    state = state.copyWith(ambientGlow: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_glowKey, enabled);
  }

  Future<void> setUsePosterAmbientColor(bool enabled) async {
    state = state.copyWith(usePosterAmbientColor: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_posterGlowKey, enabled);
  }

  Future<void> setReduceTransparency(bool enabled) async {
    state = state.copyWith(reduceTransparency: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_transparencyKey, enabled);
  }

  Future<void> setGlassBlurSigma(double sigma) async {
    final clamped = sigma.clamp(0.0, 24.0);
    state = state.copyWith(glassBlurSigma: clamped);
    await ref.read(sharedPreferencesProvider).setDouble(_blurKey, clamped);
  }

  Future<void> setGlassOpacity(double opacity) async {
    final clamped = opacity.clamp(0.08, 0.85);
    state = state.copyWith(glassOpacity: clamped);
    await ref.read(sharedPreferencesProvider).setDouble(_opacityKey, clamped);
  }

  Future<void> setCardRadiusPreset(PrisvaCardRadiusPreset preset) async {
    state = state.copyWith(cardRadiusPreset: preset);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_radiusKey, preset.name);
  }

  Future<void> setCardSizePreset(PrisvaCardSizePreset preset) async {
    state = state.copyWith(cardSizePreset: preset);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_cardSizeKey, preset.name);
  }

  Future<void> setHeroStyle(PrisvaHeroStyle style) async {
    state = state.copyWith(heroStyle: style);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_heroStyleKey, style.name);
  }

  Future<void> setHeroHeightMode(PrisvaHeroHeightMode mode) async {
    state = state.copyWith(heroHeightMode: mode);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_heroHeightKey, mode.name);
  }

  Future<void> setCategoryBarPosition(PrisvaCategoryBarPosition pos) async {
    state = state.copyWith(categoryBarPosition: pos);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_catBarPosKey, pos.name);
  }

  Future<void> setHeroPreviewMode(PrisvaHeroPreviewMode mode) async {
    state = state.copyWith(heroPreviewMode: mode);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_heroPreviewKey, mode.name);
  }

  Future<void> setBottomNavStyle(PrisvaBottomNavStyle style) async {
    state = state.copyWith(bottomNavStyle: style);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_navStyleKey, style.name);
  }

  Future<void> setNavSearchPlacement(PrisvaNavSearchPlacement place) async {
    state = state.copyWith(navSearchPlacement: place);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_navSearchKey, place.name);
  }

  Future<void> setNavLabelMode(PrisvaNavLabelMode mode) async {
    state = state.copyWith(navLabelMode: mode);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_navLabelKey, mode.name);
  }

  Future<void> setNavScrollBehavior(PrisvaNavScrollBehavior behavior) async {
    state = state.copyWith(navScrollBehavior: behavior);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_navScrollKey, behavior.name);
  }

  Future<void> setNavTabOrder(List<String> order) async {
    state = state.copyWith(navTabOrder: order);
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(_navOrderKey, order);
  }

  Future<void> toggleNavTabVisibility(String tabId) async {
    if (tabId == 'home') return;
    final next = Set<String>.from(state.hiddenNavTabs);
    if (!next.remove(tabId)) {
      next.add(tabId);
    }
    state = state.copyWith(hiddenNavTabs: next);
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(_navHiddenKey, next.toList());
  }

  Future<void> setEnable3dEffects(bool enabled) async {
    state = state.copyWith(enable3dEffects: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_enable3dKey, enabled);
  }

  Future<void> setEnableHeroTransitions(bool enabled) async {
    state = state.copyWith(enableHeroTransitions: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_enableHeroKey, enabled);
  }

  Future<void> setAutoPlayNext(bool enabled) async {
    state = state.copyWith(autoPlayNext: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_autoPlayKey, enabled);
  }

  Future<void> setCrossfadeAudio(bool enabled) async {
    state = state.copyWith(crossfadeAudio: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_crossfadeKey, enabled);
  }

  Future<void> setAudioQuality(String quality) async {
    state = state.copyWith(audioQuality: quality);
    await ref.read(sharedPreferencesProvider).setString(_qualityKey, quality);
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, PrisvaThemeState>(ThemeController.new);
