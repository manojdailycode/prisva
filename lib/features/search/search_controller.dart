import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  @override
  UniversalSearchState build() {
    return const UniversalSearchState(
      query: '',
      filter: MediaType.all,
      recentSearches: ['Dune', 'Frieren', '4K MKV'],
    );
  }

  void setQuery(String value) {
    state = state.copyWith(query: value);
  }

  void submitQuery(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    final next = [
      trimmed,
      ...state.recentSearches.where(
        (item) => item.toLowerCase() != trimmed.toLowerCase(),
      ),
    ];
    state = state.copyWith(
      query: trimmed,
      recentSearches: next.take(6).toList(),
    );
  }

  void setFilter(MediaType filter) {
    state = state.copyWith(filter: filter);
  }

  void removeRecent(String chip) {
    state = state.copyWith(
      recentSearches: state.recentSearches
          .where((item) => item != chip)
          .toList(),
    );
  }

  void resetAll() {
    state = state.copyWith(query: '', filter: MediaType.all);
  }
}

final universalSearchControllerProvider =
    NotifierProvider<UniversalSearchController, UniversalSearchState>(
      UniversalSearchController.new,
    );
