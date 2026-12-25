import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

@immutable
class UniversalSearchState {
  const UniversalSearchState({
    required this.query,
    required this.filter,
    required this.recentSearches,
  });

  final String query;
  final MediaType filter;
  final List<String> recentSearches;

  UniversalSearchState copyWith({
    String? query,
    MediaType? filter,
    List<String>? recentSearches,
  }) {
    return UniversalSearchState(
      query: query ?? this.query,
      filter: filter ?? this.filter,
      recentSearches: recentSearches ?? this.recentSearches,
    );
  }
}

/// Manages Universal Search queries, category pills, and removable recent chips.
class UniversalSearchController extends Notifier<UniversalSearchState> {
  static const _recentsKey = 'prisva_recent_searches_v1';
  static const _defaultRecents = ['Dune', 'Frieren', '4K MKV'];

  @override
  UniversalSearchState build() {
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final prefs = ref.watch(sharedPreferencesProvider);
    final stored = prefs.getStringList(_recentsKey);
    return UniversalSearchState(
      query: '',
      filter: MediaType.all,
      recentSearches:
          stored ?? (useDemoSeed ? _defaultRecents : const <String>[]),
    );
  }

  void setQuery(String value) {
    state = state.copyWith(query: value);
  }

  void submitQuery(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    if (ref.read(featureFlagsProvider).incognitoMode) {
      state = state.copyWith(query: trimmed);
      return;
    }
    final next = [
      trimmed,
      ...state.recentSearches.where(
        (item) => item.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(6).toList();
    state = state.copyWith(query: trimmed, recentSearches: next);
    unawaited(
      ref.read(sharedPreferencesProvider).setStringList(_recentsKey, next),
    );
  }

  void setFilter(MediaType filter) {
    state = state.copyWith(filter: filter);
  }

  void removeRecent(String chip) {
    final next = state.recentSearches.where((item) => item != chip).toList();
    state = state.copyWith(recentSearches: next);
    unawaited(
      ref.read(sharedPreferencesProvider).setStringList(_recentsKey, next),
    );
  }

  void resetAll() {
    state = state.copyWith(query: '', filter: MediaType.all);
  }

  Future<void> clearRecentsAndReset() async {
    state = const UniversalSearchState(
      query: '',
      filter: MediaType.all,
      recentSearches: [],
    );
    await ref.read(sharedPreferencesProvider).remove(_recentsKey);
  }
}

final universalSearchControllerProvider =
    NotifierProvider<UniversalSearchController, UniversalSearchState>(
      UniversalSearchController.new,
    );
