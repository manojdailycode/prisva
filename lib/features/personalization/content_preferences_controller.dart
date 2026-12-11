import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

@immutable
class SupportedContentLanguage {
  const SupportedContentLanguage({
    required this.code,
    required this.name,
    required this.nativeLabel,
  });

  final String code;
  final String name;
  final String nativeLabel;
}

/// Curated content discovery languages (strictly distinct from App UI text
/// and in-player audio/subtitle track selection).
const List<SupportedContentLanguage> kSupportedContentLanguages = [
  SupportedContentLanguage(code: 'te', name: 'Telugu', nativeLabel: 'తెలుగు'),
  SupportedContentLanguage(code: 'en', name: 'English', nativeLabel: 'English'),
  SupportedContentLanguage(code: 'hi', name: 'Hindi', nativeLabel: 'हिन्दी'),
  SupportedContentLanguage(code: 'ta', name: 'Tamil', nativeLabel: 'தமிழ்'),
  SupportedContentLanguage(
    code: 'ml',
    name: 'Malayalam',
    nativeLabel: 'മലയാളം',
  ),
  SupportedContentLanguage(code: 'kn', name: 'Kannada', nativeLabel: 'ಕನ್ನಡ'),
  SupportedContentLanguage(code: 'ja', name: 'Japanese', nativeLabel: '日本語'),
  SupportedContentLanguage(code: 'ko', name: 'Korean', nativeLabel: '한국어'),
  SupportedContentLanguage(code: 'es', name: 'Spanish', nativeLabel: 'Español'),
  SupportedContentLanguage(code: 'fr', name: 'French', nativeLabel: 'Français'),
];

/// Configurable Home discovery sections toggleable in Settings.
const Map<String, String> kCustomizableHomeSectionLabels = {
  'for_you': 'For You & Personalized Picks',
  'popular_lang': 'Popular in Your Languages',
  'because_watched': 'Because You Watched',
  'simulcasts': 'Simulcasts & Airing This Week',
  'top_rated': 'Top Rated & Acclaimed',
  'hidden_gems': 'Hidden Gems',
  'upcoming': 'Upcoming Releases & Seasons',
  'new_releases': 'New Releases',
  'genre_spotlight': 'Genres & Specialty Shelves',
  'trending': 'Trending',
};

const Map<String, String> kHomePresetLabels = {
  'balanced': 'Balanced',
  'movie_night': 'Movie Night',
  'binge_series': 'Binge Series',
  'anime_fan': 'Anime Fan',
  'my_language': 'My Language First',
  'minimal': 'Minimal',
};

const Set<String> _homeSectionGroups = {
  'for_you',
  'popular_lang',
  'because_watched',
  'simulcasts',
  'top_rated',
  'hidden_gems',
  'upcoming',
  'new_releases',
  'genre_spotlight',
  'trending',
};

const Map<String, Set<String>> _homePresetEnabledGroups = {
  'balanced': {
    'for_you',
    'popular_lang',
    'because_watched',
    'simulcasts',
    'top_rated',
    'hidden_gems',
    'upcoming',
    'new_releases',
    'genre_spotlight',
    'trending',
  },
  'movie_night': {
    'for_you',
    'popular_lang',
    'because_watched',
    'top_rated',
    'hidden_gems',
    'upcoming',
    'new_releases',
    'genre_spotlight',
    'trending',
  },
  'binge_series': {
    'for_you',
    'popular_lang',
    'because_watched',
    'simulcasts',
    'top_rated',
    'genre_spotlight',
    'trending',
  },
  'anime_fan': {
    'for_you',
    'simulcasts',
    'top_rated',
    'upcoming',
    'hidden_gems',
    'genre_spotlight',
    'trending',
  },
  'my_language': {
    'for_you',
    'popular_lang',
    'because_watched',
    'upcoming',
    'new_releases',
    'genre_spotlight',
    'trending',
  },
  'minimal': {'trending'},
};

@immutable
class ContentPreferencesState {
  const ContentPreferencesState({
    this.preferredLanguages = const [],
    this.hasCompletedLanguagePrompt = false,
    this.disabledSectionIds = const [],
    this.homePreset = 'balanced',
  });

  final List<String> preferredLanguages;
  final bool hasCompletedLanguagePrompt;
  final List<String> disabledSectionIds;
  final String homePreset;

  bool get isUniversalMode => preferredLanguages.isEmpty;

  bool isSectionEnabled(String id) =>
      id == 'up_next' || !disabledSectionIds.contains(id);

  String formattedLanguagesSummary() {
    if (preferredLanguages.isEmpty) return 'Universal Discovery';
    final names = preferredLanguages
        .map(languageNameForCode)
        .where((n) => n.isNotEmpty)
        .toList();
    return names.join(' · ');
  }

  static String languageNameForCode(String code) {
    final norm = code.trim().toLowerCase();
    for (final lang in kSupportedContentLanguages) {
      if (lang.code == norm) return lang.name;
    }
    return norm.toUpperCase();
  }

  ContentPreferencesState copyWith({
    List<String>? preferredLanguages,
    bool? hasCompletedLanguagePrompt,
    List<String>? disabledSectionIds,
    String? homePreset,
  }) {
    return ContentPreferencesState(
      preferredLanguages: preferredLanguages ?? this.preferredLanguages,
      hasCompletedLanguagePrompt:
          hasCompletedLanguagePrompt ?? this.hasCompletedLanguagePrompt,
      disabledSectionIds: disabledSectionIds ?? this.disabledSectionIds,
      homePreset: homePreset ?? this.homePreset,
    );
  }
}

class ContentPreferencesController extends Notifier<ContentPreferencesState> {
  static const _languagesKey = 'prisva_content_languages_v1';
  static const _promptDoneKey = 'prisva_lang_prompt_done_v1';
  static const _disabledSectionsKey = 'prisva_disabled_home_sections_v1';
  static const _homePresetKey = 'prisva_home_preset_v1';

  @override
  ContentPreferencesState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawLangs = prefs.getStringList(_languagesKey) ?? const <String>[];
    final allowedCodes = kSupportedContentLanguages.map((l) => l.code).toSet();
    final cleanedLangs = rawLangs
        .map((c) => c.trim().toLowerCase())
        .where(allowedCodes.contains)
        .toList();
    final disabled =
        prefs.getStringList(_disabledSectionsKey) ?? const <String>[];
    final storedPreset = prefs.getString(_homePresetKey) ?? 'balanced';
    return ContentPreferencesState(
      preferredLanguages: cleanedLangs,
      hasCompletedLanguagePrompt: prefs.getBool(_promptDoneKey) ?? false,
      disabledSectionIds: disabled.where((id) => id != 'up_next').toList(),
      homePreset: kHomePresetLabels.containsKey(storedPreset)
          ? storedPreset
          : 'custom',
    );
  }

  /// Suggests initial discovery language pill(s) from OS locale without silently forcing them.
  static List<String> suggestLanguagesFromLocale(Locale? locale) {
    final code = (locale?.languageCode ?? '').trim().toLowerCase();
    final supported = kSupportedContentLanguages.map((l) => l.code).toSet();
    if (code.isNotEmpty && supported.contains(code)) {
      return [code];
    }
    final country = (locale?.countryCode ?? '').trim().toUpperCase();
    if (country == 'IN') return const ['en'];
    return const ['en'];
  }

  Future<void> setPreferredLanguages(
    List<String> codes, {
    bool markPromptCompleted = true,
  }) async {
    final allowed = kSupportedContentLanguages.map((l) => l.code).toSet();
    final clean = <String>[];
    for (final c in codes) {
      final norm = c.trim().toLowerCase();
      if (allowed.contains(norm) && !clean.contains(norm)) {
        clean.add(norm);
      }
    }
    state = state.copyWith(
      preferredLanguages: clean,
      hasCompletedLanguagePrompt: markPromptCompleted
          ? true
          : state.hasCompletedLanguagePrompt,
    );
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_languagesKey, clean);
    if (markPromptCompleted) {
      await prefs.setBool(_promptDoneKey, true);
    }
    PrisvaLogger.log(
      'Personalize',
      'Preferred content languages -> ${clean.isEmpty ? 'Universal' : clean.join(',')}',
    );
  }

  Future<void> toggleLanguage(String code) async {
    final norm = code.trim().toLowerCase();
    final next = List<String>.from(state.preferredLanguages);
    if (next.contains(norm)) {
      next.remove(norm);
    } else {
      next.add(norm);
    }
    await setPreferredLanguages(next, markPromptCompleted: false);
  }

  Future<void> skipToUniversal() async {
    await setPreferredLanguages(const [], markPromptCompleted: true);
  }

  Future<void> setSectionEnabled(String groupKey, bool enabled) async {
    if (groupKey == 'up_next') return;
    if (!kCustomizableHomeSectionLabels.containsKey(groupKey)) {
      throw ArgumentError.value(groupKey, 'groupKey', 'Unknown Home section');
    }
    final next = List<String>.from(state.disabledSectionIds);
    if (enabled) {
      next.remove(groupKey);
    } else if (!next.contains(groupKey)) {
      next.add(groupKey);
    }
    state = state.copyWith(disabledSectionIds: next, homePreset: 'custom');
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_disabledSectionsKey, next);
    await prefs.setString(_homePresetKey, 'custom');
  }

  Future<void> setHomePreset(String presetId) async {
    final enabledGroups = _homePresetEnabledGroups[presetId];
    if (enabledGroups == null) {
      throw ArgumentError.value(presetId, 'presetId', 'Unknown Home preset');
    }
    final disabled = _homeSectionGroups
        .where((group) => !enabledGroups.contains(group))
        .toList();
    state = state.copyWith(disabledSectionIds: disabled, homePreset: presetId);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_disabledSectionsKey, disabled);
    await prefs.setString(_homePresetKey, presetId);
  }

  Future<void> restoreHomeConfiguration({
    required List<String> disabledSectionIds,
    required String presetId,
  }) async {
    final disabled = disabledSectionIds
        .where((id) => id != 'up_next')
        .toSet()
        .toList();
    final validPreset = kHomePresetLabels.containsKey(presetId)
        ? presetId
        : 'custom';
    state = state.copyWith(
      disabledSectionIds: disabled,
      homePreset: validPreset,
    );
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_disabledSectionsKey, disabled);
    await prefs.setString(_homePresetKey, validPreset);
  }
}

final contentPreferencesProvider =
    NotifierProvider<ContentPreferencesController, ContentPreferencesState>(
      ContentPreferencesController.new,
    );
