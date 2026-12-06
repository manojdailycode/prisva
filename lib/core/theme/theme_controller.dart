import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';

/// SharedPreferences provider overridden at app boot or inside tests.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

@immutable
class PrisvaThemeState {
  const PrisvaThemeState({
    this.themeMode = ThemeMode.dark,
    this.mood = PrisvaMood.platinum,
    this.ambientGlow = true,
    this.reduceTransparency = false,
  });

  final ThemeMode themeMode;
  final PrisvaMood mood;
  final bool ambientGlow;
  final bool reduceTransparency;

  PrisvaThemeState copyWith({
    ThemeMode? themeMode,
    PrisvaMood? mood,
    bool? ambientGlow,
    bool? reduceTransparency,
  }) {
    return PrisvaThemeState(
      themeMode: themeMode ?? this.themeMode,
      mood: mood ?? this.mood,
      ambientGlow: ambientGlow ?? this.ambientGlow,
      reduceTransparency: reduceTransparency ?? this.reduceTransparency,
    );
  }
}

/// Persisted dynamic theme and mood state controller.
class ThemeController extends Notifier<PrisvaThemeState> {
  static const _modeKey = 'prisva_theme_mode';
  static const _moodKey = 'prisva_theme_mood';
  static const _glowKey = 'prisva_ambient_glow';
  static const _transparencyKey = 'prisva_reduce_transparency';

  @override
  PrisvaThemeState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final modeName = prefs.getString(_modeKey);
    final moodName = prefs.getString(_moodKey);
    return PrisvaThemeState(
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => ThemeMode.dark,
      ),
      mood: PrisvaMood.values.firstWhere(
        (m) => m.name == moodName,
        orElse: () => PrisvaMood.platinum,
      ),
      ambientGlow: prefs.getBool(_glowKey) ?? true,
      reduceTransparency: prefs.getBool(_transparencyKey) ?? false,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    PrisvaLogger.log('Theme', 'ThemeMode -> ${mode.name}');
    await ref.read(sharedPreferencesProvider).setString(_modeKey, mode.name);
  }

  Future<void> setMood(PrisvaMood mood) async {
    state = state.copyWith(mood: mood);
    PrisvaLogger.log('Theme', 'Mood -> ${mood.name}');
    await ref.read(sharedPreferencesProvider).setString(_moodKey, mood.name);
  }

  Future<void> setAmbientGlow(bool enabled) async {
    state = state.copyWith(ambientGlow: enabled);
    await ref.read(sharedPreferencesProvider).setBool(_glowKey, enabled);
  }

  Future<void> setReduceTransparency(bool enabled) async {
    state = state.copyWith(reduceTransparency: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_transparencyKey, enabled);
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, PrisvaThemeState>(ThemeController.new);
