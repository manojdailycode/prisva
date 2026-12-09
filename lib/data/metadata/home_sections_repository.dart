import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/personalization/home_personalization_engine.dart';

class _CachedPage {
  const _CachedPage({required this.expiresAt, required this.data});
  final DateTime expiresAt;
  final PaginatedMediaPage data;
}

/// Cached repository backing lazy Home rows and paginated Browse screens across
/// TMDB, AniList/Jikan fallback, and local user personalization signals.
class HomeSectionsRepository {
  HomeSectionsRepository({
    required this.tmdb,
    required this.anilist,
    required this.mockRepo,
  });

  static const Duration _cacheTtl = Duration(minutes: 10);

  final TmdbMetadataService tmdb;
  final AniListJikanService anilist;
  final MockCatalogRepository mockRepo;
  final Map<String, _CachedPage> _pageCache = {};

  void clearCache() => _pageCache.clear();

  Future<List<MediaItem>> resolveSectionItems({
    required HomeSectionConfig section,
    required List<MediaItem> baseCatalog,
    required UserTasteProfile taste,
    required MetadataCredentialsState creds,
    required bool useDemoSeed,
  }) async {
    final pool = baseCatalog.isNotEmpty
        ? baseCatalog
        : (useDemoSeed ? mockRepo.fetchCatalog() : const <MediaItem>[]);

    switch (section.type) {
      case HomeSectionType.recommended:
        final typeScoped = section.categoryMode == MediaType.all
            ? pool
            : pool.where((i) => i.type == section.categoryMode).toList();
        var ranked = HomePersonalizationEngine.rankForYou(typeScoped, taste);
        if (ranked.length < 6 &&
            creds.hasTmdbKey &&
            section.categoryMode != MediaType.anime) {
          final page = await fetchBrowsePage(
            query: section.browseQuery,
            page: 1,
            creds: creds,
            useDemoSeed: useDemoSeed,
            fallbackPool: pool,
          );
          final seen = {for (final x in ranked) x.id};
          ranked = [...ranked, ...page.items.where((i) => seen.add(i.id))];
        }
        return ranked.take(18).toList();

      case HomeSectionType.popularByLanguage:
        if (!creds.hasTmdbKey) {
          final matches = pool
              .where(
                (i) =>
                    (section.categoryMode == MediaType.all ||
                        i.type == section.categoryMode) &&
                    i.originalLanguage == section.languageCode,
              )
              .toList();
          if (matches.length >= 4) return matches;
          // Graceful universal fallback when sparse/offline.
          final fallback = pool
              .where(
                (i) =>
                    section.categoryMode == MediaType.all ||
                    i.type == section.categoryMode,
              )
              .take(12)
              .toList();
          return [...matches, ...fallback.where((f) => !matches.contains(f))];
        }
        final langPage = await fetchBrowsePage(
          query: section.browseQuery,
          page: 1,
          creds: creds,
          useDemoSeed: useDemoSeed,
          fallbackPool: pool,
        );
        if (langPage.items.length >= 4) return langPage.items;
        // Case D fallback: blend matching language items with universal catalog so home is never empty.
        final extra = pool
            .where(
              (i) =>
                  (section.categoryMode == MediaType.all ||
                      i.type == section.categoryMode) &&
                  !langPage.items.any((x) => x.id == i.id),
            )
            .take(10)
            .toList();
        return [...langPage.items, ...extra];

      case HomeSectionType.hiddenGems:
        if (creds.hasTmdbKey || section.categoryMode == MediaType.anime) {
          final gemsPage = await fetchBrowsePage(
            query: section.browseQuery,
            page: 1,
            creds: creds,
            useDemoSeed: useDemoSeed,
            fallbackPool: pool,
          );
          if (gemsPage.items.isNotEmpty) return gemsPage.items;
        }
        return HomePersonalizationEngine.deriveHiddenGems(
          pool,
          typeFilter: section.categoryMode == MediaType.all
              ? null
              : section.categoryMode,
        );

      case HomeSectionType.trending:
        final direct = pool
            .where(
              (i) =>
                  (section.categoryMode == MediaType.all ||
                      i.type == section.categoryMode) &&
                  !i.isUpcoming(),
            )
            .toList();
        if (direct.length >= 6) return direct.take(18).toList();
        final page = await fetchBrowsePage(
          query: section.browseQuery,
          page: 1,
          creds: creds,
          useDemoSeed: useDemoSeed,
          fallbackPool: pool,
        );
        return page.items.isNotEmpty ? page.items : direct;

      case HomeSectionType.upcoming:
        final upLocal = pool
            .where(
              (i) =>
                  (section.categoryMode == MediaType.all ||
                      i.type == section.categoryMode) &&
                  (i.isUpcoming() || i.nextEpisodeDate != null),
            )
            .toList();
        if (upLocal.length >= 6 ||
            (!creds.hasTmdbKey && section.categoryMode != MediaType.anime)) {
          return upLocal;
        }
        final page = await fetchBrowsePage(
          query: section.browseQuery,
          page: 1,
          creds: creds,
          useDemoSeed: useDemoSeed,
          fallbackPool: pool,
        );
        final seen = {for (final i in upLocal) i.id};
        return [...upLocal, ...page.items.where((i) => seen.add(i.id))];

      default:
        final page = await fetchBrowsePage(
          query: section.browseQuery,
          page: 1,
          creds: creds,
          useDemoSeed: useDemoSeed,
          fallbackPool: pool,
        );
        return page.items;
    }
  }

  Future<PaginatedMediaPage> fetchBrowsePage({
    required BrowseQueryConfig query,
    required int page,
    required MetadataCredentialsState creds,
    required bool useDemoSeed,
    List<MediaItem> fallbackPool = const [],
    String? searchText,
  }) async {
    final cacheKey =
        '${query.hashCode}|p=$page|lang=${creds.metadataLanguage}|adult=${creds.includeAdult}|q=${searchText ?? ''}';
    final hit = _pageCache[cacheKey];
    if (hit != null && hit.expiresAt.isAfter(DateTime.now())) {
      return hit.data;
    }

    PaginatedMediaPage result;
    final pool = fallbackPool.isNotEmpty
        ? fallbackPool
        : (useDemoSeed ? mockRepo.fetchCatalog() : const <MediaItem>[]);

    if (query.mediaType == MediaType.anime ||
        query.sourceKind == BrowseSourceKind.anilistQuery ||
        query.sourceKind == BrowseSourceKind.anilistRecommendations) {
      result = await anilist.discoverAnimePage(
        query: query,
        page: page,
        includeAdult: creds.includeAdult,
        proxyUrl: creds.tmdbProxyUrl,
        searchText: searchText,
      );
      if (result.items.isEmpty && page == 1) {
        result = PaginatedMediaPage(
          items: _filterPoolLocally(pool, query, searchText: searchText),
          page: 1,
          hasMore: false,
        );
      }
    } else if (creds.hasTmdbKey) {
      if (searchText != null && searchText.trim().isNotEmpty) {
        final raw = await tmdb.searchMulti(
          query: searchText.trim(),
          apiKey: creds.tmdbApiKey,
          proxyUrl: creds.tmdbProxyUrl,
          language: creds.metadataLanguage,
          includeAdult: creds.includeAdult,
        );
        final filtered = _filterPoolLocally(raw, query, searchText: searchText);
        result = PaginatedMediaPage(items: filtered, page: 1, hasMore: false);
      } else {
        result = await tmdb.discoverCatalogPage(
          query: query,
          page: page,
          apiKey: creds.tmdbApiKey,
          proxyUrl: creds.tmdbProxyUrl,
          language: creds.metadataLanguage,
          includeAdult: creds.includeAdult,
        );
        if (result.items.isEmpty && page == 1 && pool.isNotEmpty) {
          result = PaginatedMediaPage(
            items: _filterPoolLocally(pool, query),
            page: 1,
            hasMore: false,
          );
        }
      }
    } else {
      result = PaginatedMediaPage(
        items: page == 1
            ? _filterPoolLocally(pool, query, searchText: searchText)
            : const [],
        page: page,
        hasMore: false,
      );
    }

    if (result.items.isNotEmpty) {
      _pageCache[cacheKey] = _CachedPage(
        expiresAt: DateTime.now().add(_cacheTtl),
        data: result,
      );
    }
    return result;
  }

  static List<MediaItem> _filterPoolLocally(
    List<MediaItem> pool,
    BrowseQueryConfig query, {
    String? searchText,
  }) {
    final qText = searchText?.trim().toLowerCase() ?? '';
    final filtered = pool.where((item) {
      if (query.mediaType != MediaType.all && item.type != query.mediaType) {
        return false;
      }
      if (qText.isNotEmpty && !item.title.toLowerCase().contains(qText)) {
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
      if (query.year != null && item.year != query.year) {
        return false;
      }
      if (query.minRating != null && item.rating < query.minRating!) {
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
}

final homeSectionsRepositoryProvider = Provider<HomeSectionsRepository>((ref) {
  return HomeSectionsRepository(
    tmdb: ref.watch(tmdbMetadataServiceProvider),
    anilist: ref.watch(anilistJikanServiceProvider),
    mockRepo: ref.watch(mockCatalogRepositoryProvider),
  );
});

/// Lazy per-section provider invoked as Home swimlanes scroll into view.
final homeSectionItemsProvider =
    FutureProvider.family<List<MediaItem>, HomeSectionConfig>((
      ref,
      section,
    ) async {
      final creds = ref.watch(metadataCredentialsProvider);
      final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
      final catalog =
          ref.watch(liveCatalogProvider).valueOrNull ?? const <MediaItem>[];
      final library = ref.watch(libraryControllerProvider);
      final contentPrefs = ref.watch(contentPreferencesProvider);
      final taste = UserTasteProfile.from(
        contentPrefs: contentPrefs,
        library: library,
        catalogPool: catalog,
      );
      return ref
          .read(homeSectionsRepositoryProvider)
          .resolveSectionItems(
            section: section,
            baseCatalog: catalog,
            taste: taste,
            creds: creds,
            useDemoSeed: useDemoSeed,
          );
    });
