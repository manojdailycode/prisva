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
  'up_next': 'Up Next / Continue Watching',
  'for_you': 'For You & Personalized Picks',
  'popular_lang': 'Popular in Your Languages',
  'because_watched': 'Because You Watched',
  'simulcasts': 'Simulcasts & Airing This Week',
  'top_rated': 'Top Rated & Acclaimed',
  'hidden_gems': 'Hidden Gems',
  'upcoming': 'Upcoming Releases & Seasons',
};

@immutable
class ContentPreferencesState {
  const ContentPreferencesState({
    this.preferredLanguages = const [],
    this.hasCompletedLanguagePrompt = false,
    this.disabledSectionIds = const [],
  });

  final List<String> preferredLanguages;
  final bool hasCompletedLanguagePrompt;
  final List<String> disabledSectionIds;

  bool get isUniversalMode => preferredLanguages.isEmpty;

  bool isSectionEnabled(String id) => !disabledSectionIds.contains(id);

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
  }) {
    return ContentPreferencesState(
      preferredLanguages: preferredLanguages ?? this.preferredLanguages,
      hasCompletedLanguagePrompt:
          hasCompletedLanguagePrompt ?? this.hasCompletedLanguagePrompt,
      disabledSectionIds: disabledSectionIds ?? this.disabledSectionIds,
    );
  }
}

class ContentPreferencesController extends Notifier<ContentPreferencesState> {
  static const _languagesKey = 'prisva_content_languages_v1';
  static const _promptDoneKey = 'prisva_lang_prompt_done_v1';
  static const _disabledSectionsKey = 'prisva_disabled_home_sections_v1';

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
    return ContentPreferencesState(
      preferredLanguages: cleanedLangs,
      hasCompletedLanguagePrompt: prefs.getBool(_promptDoneKey) ?? false,
      disabledSectionIds: disabled,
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
    final next = List<String>.from(state.disabledSectionIds);
    if (enabled) {
      next.remove(groupKey);
    } else if (!next.contains(groupKey)) {
      next.add(groupKey);
    }
    state = state.copyWith(disabledSectionIds: next);
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(_disabledSectionsKey, next);
  }
}

final contentPreferencesProvider =
    NotifierProvider<ContentPreferencesController, ContentPreferencesState>(
      ContentPreferencesController.new,
    );
