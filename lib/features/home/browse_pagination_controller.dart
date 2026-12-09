import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/data/metadata/home_sections_repository.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

@immutable
class BrowsePaginatedState {
  const BrowsePaginatedState({
    required this.initialQuery,
    required this.activeQuery,
    this.items = const [],
    this.page = 1,
    this.hasMore = false,
    this.isInitialLoading = true,
    this.isLoadingMore = false,
    this.errorMessage,
    this.loadMoreError,
    this.searchQuery = '',
  });

  final BrowseQueryConfig initialQuery;
  final BrowseQueryConfig activeQuery;
  final List<MediaItem> items;
  final int page;
  final bool hasMore;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final String? errorMessage;
  final String? loadMoreError;
  final String searchQuery;

  bool get hasCustomFilters =>
      activeQuery.genre != null ||
      activeQuery.languageCode != null ||
      activeQuery.decadeStart != null ||
      activeQuery.year != null ||
      activeQuery.animeSeason != null ||
      searchQuery.trim().isNotEmpty;

  BrowsePaginatedState copyWith({
    BrowseQueryConfig? activeQuery,
    List<MediaItem>? items,
    int? page,
    bool? hasMore,
    bool? isInitialLoading,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearError = false,
    String? loadMoreError,
    bool clearLoadMoreError = false,
    String? searchQuery,
  }) {
    return BrowsePaginatedState(
      initialQuery: initialQuery,
      activeQuery: activeQuery ?? this.activeQuery,
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

/// Paginated Browse controller supporting scroll-end page appends, live filter
/// updates, search-within-category, request-ID cancellation, and error retry.
class BrowsePaginationNotifier
    extends AutoDisposeFamilyNotifier<BrowsePaginatedState, BrowseQueryConfig> {
  int _requestId = 0;
  bool _disposed = false;

  @override
  BrowsePaginatedState build(BrowseQueryConfig arg) {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final hasTmdbKey = ref.watch(
      metadataCredentialsProvider.select((c) => c.hasTmdbKey),
    );
    final liveItems =
        ref.read(liveCatalogProvider).valueOrNull ?? const <MediaItem>[];
    final seedPool = liveItems.isNotEmpty
        ? liveItems
        : (useDemoSeed
              ? ref.read(mockCatalogRepositoryProvider).fetchCatalog()
              : const <MediaItem>[]);

    final needsNetwork =
        (hasTmdbKey && arg.mediaType != MediaType.anime) ||
        arg.sourceKind == BrowseSourceKind.anilistQuery;

    if (!needsNetwork) {
      final filtered = _applyLocalFallback(seedPool, arg, '');
      return BrowsePaginatedState(
        initialQuery: arg,
        activeQuery: arg,
        items: filtered,
        page: 1,
        hasMore: false,
        isInitialLoading: false,
      );
    }

    final initialTicket = _requestId;
    Future.microtask(() {
      if (_disposed || _requestId != initialTicket) return;
      _fetchFirstPage(arg, '');
    });
    return BrowsePaginatedState(
      initialQuery: arg,
      activeQuery: arg,
      isInitialLoading: true,
    );
  }

  List<MediaItem> _fallbackPool() {
    final useDemoSeed = ref.read(useDemoCatalogSeedProvider);
    final liveItems =
        ref.read(liveCatalogProvider).valueOrNull ?? const <MediaItem>[];
    if (liveItems.isNotEmpty) return liveItems;
    if (useDemoSeed) {
      return ref.read(mockCatalogRepositoryProvider).fetchCatalog();
    }
    return const <MediaItem>[];
  }

  static List<MediaItem> _applyLocalFallback(
    List<MediaItem> pool,
    BrowseQueryConfig query,
    String searchQuery,
  ) {
    final q = searchQuery.trim().toLowerCase();
    final filtered = pool.where((item) {
      if (query.mediaType != MediaType.all && item.type != query.mediaType) {
        return false;
      }
      if (q.isNotEmpty && !item.title.toLowerCase().contains(q)) {
        return false;
      }
      if (query.genre != null && query.genre!.isNotEmpty) {
        final want = query.genre!.toLowerCase();
        if (!item.genres.any((g) => g.toLowerCase().contains(want))) {
          return false;
        }
      }
      if (query.languageCode != null &&
          query.languageCode!.isNotEmpty &&
          item.originalLanguage != null &&
          item.originalLanguage!.toLowerCase() !=
              query.languageCode!.toLowerCase()) {
        return false;
      }
      if (query.decadeStart != null &&
          (item.year < query.decadeStart! ||
              item.year > query.decadeStart! + 9)) {
        return false;
      }
      if (query.sort == BrowseSortMode.upcoming &&
          !item.isUpcoming() &&
          item.nextEpisodeDate == null) {
        return false;
      }
      return true;
    }).toList();

    switch (query.sort) {
      case BrowseSortMode.topRated:
        filtered.sort((a, b) => b.rating.compareTo(a.rating));
      case BrowseSortMode.newest:
        filtered.sort((a, b) => b.year.compareTo(a.year));
      case BrowseSortMode.upcoming:
        filtered.sort((a, b) {
          final da = a.releaseDate ?? a.nextEpisodeDate ?? DateTime(2099);
          final db = b.releaseDate ?? b.nextEpisodeDate ?? DateTime(2099);
          return da.compareTo(db);
        });
      case BrowseSortMode.trending:
        break;
    }
    return filtered;
  }

  Future<void> _fetchFirstPage(
    BrowseQueryConfig query,
    String searchText,
  ) async {
    final reqId = ++_requestId;
    final repo = ref.read(homeSectionsRepositoryProvider);
    final creds = ref.read(metadataCredentialsProvider);
    final useDemoSeed = ref.read(useDemoCatalogSeedProvider);
    final pool = _fallbackPool();

    try {
      final result = await repo.fetchBrowsePage(
        query: query,
        page: 1,
        creds: creds,
        useDemoSeed: useDemoSeed,
        fallbackPool: pool,
        searchText: searchText,
      );
      if (_disposed || reqId != _requestId) return;
      state = state.copyWith(
        activeQuery: query,
        searchQuery: searchText,
        items: result.items,
        page: 1,
        hasMore: result.hasMore,
        isInitialLoading: false,
        isLoadingMore: false,
        clearError: true,
        clearLoadMoreError: true,
      );
    } catch (_) {
      if (_disposed || reqId != _requestId) return;
      state = state.copyWith(
        activeQuery: query,
        searchQuery: searchText,
        items: _applyLocalFallback(pool, query, searchText),
        page: 1,
        hasMore: false,
        isInitialLoading: false,
        isLoadingMore: false,
        errorMessage: 'Unable to load catalog right now.',
      );
    }
  }

  Future<void> refresh() async {
    ref.read(homeSectionsRepositoryProvider).clearCache();
    state = state.copyWith(
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(state.activeQuery, state.searchQuery);
  }

  Future<void> loadMore() async {
    if (state.isInitialLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.loadMoreError != null) {
      return;
    }
    await _fetchNextPage();
  }

  Future<void> retryLoadMore() async {
    if (state.isLoadingMore) return;
    state = state.copyWith(clearLoadMoreError: true);
    await _fetchNextPage();
  }

  Future<void> _fetchNextPage() async {
    final nextPage = state.page + 1;
    final reqId = _requestId;
    state = state.copyWith(isLoadingMore: true, clearLoadMoreError: true);

    final repo = ref.read(homeSectionsRepositoryProvider);
    final creds = ref.read(metadataCredentialsProvider);
    final useDemoSeed = ref.read(useDemoCatalogSeedProvider);

    try {
      final result = await repo.fetchBrowsePage(
        query: state.activeQuery,
        page: nextPage,
        creds: creds,
        useDemoSeed: useDemoSeed,
        fallbackPool: _fallbackPool(),
        searchText: state.searchQuery,
      );
      if (_disposed || reqId != _requestId) return;

      final existingIds = state.items.map((e) => e.id).toSet();
      final appended = <MediaItem>[
        ...state.items,
        for (final item in result.items)
          if (existingIds.add(item.id)) item,
      ];
      state = state.copyWith(
        items: appended,
        page: nextPage,
        hasMore: result.hasMore && result.items.isNotEmpty,
        isLoadingMore: false,
        clearLoadMoreError: true,
      );
    } catch (_) {
      if (_disposed || reqId != _requestId) return;
      state = state.copyWith(
        isLoadingMore: false,
        loadMoreError: 'Could not load next page',
      );
    }
  }

  Future<void> updateSort(BrowseSortMode mode) async {
    final next = state.activeQuery.copyWith(sort: mode);
    state = state.copyWith(
      activeQuery: next,
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(next, state.searchQuery);
  }

  Future<void> setGenre(String? genre) async {
    final next = genre == null
        ? state.activeQuery.copyWith(clearGenre: true)
        : state.activeQuery.copyWith(genre: genre);
    state = state.copyWith(
      activeQuery: next,
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(next, state.searchQuery);
  }

  Future<void> setLanguage(String? languageCode) async {
    final next = languageCode == null
        ? state.activeQuery.copyWith(clearLanguage: true)
        : state.activeQuery.copyWith(languageCode: languageCode);
    state = state.copyWith(
      activeQuery: next,
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(next, state.searchQuery);
  }

  Future<void> setDecade(int? decadeStart) async {
    final next = decadeStart == null
        ? state.activeQuery.copyWith(clearDecade: true)
        : state.activeQuery.copyWith(decadeStart: decadeStart);
    state = state.copyWith(
      activeQuery: next,
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(next, state.searchQuery);
  }

  Future<void> setAnimeSeason(String? season, int? year) async {
    final next = season == null
        ? state.activeQuery.copyWith(
            clearAnimeSeason: true,
            clearAnimeYear: true,
          )
        : state.activeQuery.copyWith(animeSeason: season, animeYear: year);
    state = state.copyWith(
      activeQuery: next,
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(next, state.searchQuery);
  }

  Future<void> setSearchQuery(String queryText) async {
    final cleaned = queryText.trim();
    if (cleaned == state.searchQuery) return;
    state = state.copyWith(
      searchQuery: cleaned,
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(state.activeQuery, cleaned);
  }

  Future<void> clearFilters() async {
    final reset = state.initialQuery;
    state = state.copyWith(
      activeQuery: reset,
      searchQuery: '',
      isInitialLoading: true,
      clearError: true,
      clearLoadMoreError: true,
    );
    await _fetchFirstPage(reset, '');
  }
}

final browsePaginationProvider = NotifierProvider.autoDispose
    .family<BrowsePaginationNotifier, BrowsePaginatedState, BrowseQueryConfig>(
      BrowsePaginationNotifier.new,
    );
