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
    this.autoPlayNext = true,
    this.crossfadeAudio = false,
    this.audioQuality = 'High',
  });

  final ThemeMode themeMode;
  final PrisvaMood mood;
  final bool ambientGlow;
  final bool reduceTransparency;
  final bool autoPlayNext;
  final bool crossfadeAudio;
  final String audioQuality;

  PrisvaThemeState copyWith({
    ThemeMode? themeMode,
    PrisvaMood? mood,
    bool? ambientGlow,
    bool? reduceTransparency,
    bool? autoPlayNext,
    bool? crossfadeAudio,
    String? audioQuality,
  }) {
    return PrisvaThemeState(
      themeMode: themeMode ?? this.themeMode,
      mood: mood ?? this.mood,
      ambientGlow: ambientGlow ?? this.ambientGlow,
      reduceTransparency: reduceTransparency ?? this.reduceTransparency,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      crossfadeAudio: crossfadeAudio ?? this.crossfadeAudio,
      audioQuality: audioQuality ?? this.audioQuality,
    );
  }
}

/// Persisted dynamic theme and mood state controller.
class ThemeController extends Notifier<PrisvaThemeState> {
  static const _modeKey = 'prisva_theme_mode';
  static const _moodKey = 'prisva_theme_mood';
  static const _glowKey = 'prisva_ambient_glow';
  static const _transparencyKey = 'prisva_reduce_transparency';
  static const _autoPlayKey = 'prisva_auto_play_next';
  static const _crossfadeKey = 'prisva_crossfade_audio';
  static const _qualityKey = 'prisva_audio_quality';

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
