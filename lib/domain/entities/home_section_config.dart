import 'package:meta/meta.dart' show immutable;

import 'package:prisva_app/domain/entities/media_item.dart';

enum HomeSectionType {
  continueWatching,
  recommended,
  becauseYouWatched,
  trending,
  popularByLanguage,
  newReleases,
  airingThisWeek,
  seasonalAnime,
  topRated,
  completedSeries,
  miniSeries,
  genreSpotlight,
  animeMovies,
  hiddenGems,
  upcoming,
}

enum BrowseSourceKind {
  mixedTrending,
  tmdbDiscoverMovie,
  tmdbDiscoverTv,
  tmdbUpcomingMovie,
  tmdbOnTheAirTv,
  tmdbRecommendations,
  anilistQuery,
  anilistRecommendations,
}

enum BrowseSortMode {
  trending('Trending'),
  topRated('Top Rated'),
  newest('Newest'),
  upcoming('Upcoming');

  const BrowseSortMode(this.label);
  final String label;
}

@immutable
class PaginatedMediaPage {
  const PaginatedMediaPage({
    required this.items,
    required this.page,
    required this.hasMore,
    this.totalPages = 1,
  });

  final List<MediaItem> items;
  final int page;
  final bool hasMore;
  final int totalPages;
}

/// Immutable query specification passed from any Home row (`See All ›`)
/// or quick-filter chip into `BrowseCatalogScreen`.
@immutable
class BrowseQueryConfig {
  const BrowseQueryConfig({
    required this.id,
    required this.title,
    required this.categorySlug,
    required this.sourceKind,
    this.mediaType = MediaType.all,
    this.sort = BrowseSortMode.trending,
    this.genre,
    this.languageCode,
    this.year,
    this.decadeStart,
    this.minRating,
    this.minVoteCount,
    this.maxVoteCount,
    this.withStatus,
    this.withType,
    this.animeSeason,
    this.animeYear,
    this.animeFormat,
    this.animeStatus,
    this.seedMediaId,
    this.seedTmdbId,
    this.seedAnilistId,
    this.seedMediaType,
  });

  factory BrowseQueryConfig.fromSlug(
    String categorySlug, {
    String? titleOverride,
    String? sectionId,
    String? languageCode,
    String? genre,
    BrowseSortMode? sortOverride,
    String? animeSeason,
    int? animeYear,
    String? seedMediaId,
  }) {
    final slug = categorySlug.toLowerCase();
    final effectiveSort =
        sortOverride ??
        (slug == 'upcoming'
            ? BrowseSortMode.upcoming
            : BrowseSortMode.trending);

    if (sectionId == 'popular_lang' &&
        languageCode != null &&
        languageCode.isNotEmpty) {
      return BrowseQueryConfig(
        id: 'browse_${slug}_lang_$languageCode',
        title: titleOverride ?? 'Popular in ${languageCode.toUpperCase()}',
        categorySlug: slug,
        sourceKind: slug == 'series'
            ? BrowseSourceKind.tmdbDiscoverTv
            : BrowseSourceKind.tmdbDiscoverMovie,
        mediaType: slug == 'series' ? MediaType.series : MediaType.movie,
        sort: effectiveSort,
        languageCode: languageCode,
        minVoteCount: 20,
      );
    }

    switch (slug) {
      case 'movies':
        return BrowseQueryConfig(
          id: sectionId ?? 'movies_trending',
          title: titleOverride ?? 'Trending Movies',
          categorySlug: 'movies',
          sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
          mediaType: MediaType.movie,
          sort: effectiveSort,
          genre: genre,
          languageCode: languageCode,
        );
      case 'series':
        return BrowseQueryConfig(
          id: sectionId ?? 'series_popular',
          title: titleOverride ?? 'Top TV Series',
          categorySlug: 'series',
          sourceKind: BrowseSourceKind.tmdbDiscoverTv,
          mediaType: MediaType.series,
          sort: effectiveSort,
          genre: genre,
          languageCode: languageCode,
        );
      case 'anime':
        return BrowseQueryConfig(
          id: sectionId ?? 'anime_trending',
          title: titleOverride ?? 'Trending & Airing Anime',
          categorySlug: 'anime',
          sourceKind: BrowseSourceKind.anilistQuery,
          mediaType: MediaType.anime,
          sort: effectiveSort,
          genre: genre,
          animeSeason: animeSeason,
          animeYear: animeYear,
          animeStatus: sectionId == 'anime_simulcasts' ? 'RELEASING' : null,
        );
      case 'upcoming':
        return BrowseQueryConfig(
          id: sectionId ?? 'upcoming_all',
          title: titleOverride ?? 'Upcoming Releases',
          categorySlug: 'upcoming',
          sourceKind: BrowseSourceKind.tmdbUpcomingMovie,
          mediaType: MediaType.movie,
          sort: BrowseSortMode.upcoming,
        );
      default:
        return BrowseQueryConfig(
          id: sectionId ?? 'explore_all',
          title: titleOverride ?? 'Explore Catalog',
          categorySlug: slug,
          sourceKind: BrowseSourceKind.mixedTrending,
          mediaType: MediaType.all,
          sort: effectiveSort,
          genre: genre,
          languageCode: languageCode,
          seedMediaId: seedMediaId,
        );
    }
  }

  final String id;
  final String title;
  final String categorySlug;
  final BrowseSourceKind sourceKind;
  final MediaType mediaType;
  final BrowseSortMode sort;
  final String? genre;
  final String? languageCode;
  final int? year;
  final int? decadeStart;
  final double? minRating;
  final int? minVoteCount;
  final int? maxVoteCount;
  final String? withStatus;
  final String? withType;
  final String? animeSeason;
  final int? animeYear;
  final String? animeFormat;
  final String? animeStatus;
  final String? seedMediaId;
  final int? seedTmdbId;
  final int? seedAnilistId;
  final MediaType? seedMediaType;

  BrowseQueryConfig copyWith({
    String? title,
    BrowseSortMode? sort,
    String? genre,
    bool clearGenre = false,
    String? languageCode,
    bool clearLanguage = false,
    int? year,
    bool clearYear = false,
    int? decadeStart,
    bool clearDecade = false,
    double? minRating,
    bool clearMinRating = false,
    String? animeSeason,
    bool clearAnimeSeason = false,
    int? animeYear,
    bool clearAnimeYear = false,
  }) {
    return BrowseQueryConfig(
      id: id,
      title: title ?? this.title,
      categorySlug: categorySlug,
      sourceKind: sourceKind,
      mediaType: mediaType,
      sort: sort ?? this.sort,
      genre: clearGenre ? null : (genre ?? this.genre),
      languageCode: clearLanguage ? null : (languageCode ?? this.languageCode),
      year: clearYear ? null : (year ?? this.year),
      decadeStart: clearDecade ? null : (decadeStart ?? this.decadeStart),
      minRating: clearMinRating ? null : (minRating ?? this.minRating),
      minVoteCount: minVoteCount,
      maxVoteCount: maxVoteCount,
      withStatus: withStatus,
      withType: withType,
      animeSeason: clearAnimeSeason ? null : (animeSeason ?? this.animeSeason),
      animeYear: clearAnimeYear ? null : (animeYear ?? this.animeYear),
      animeFormat: animeFormat,
      animeStatus: animeStatus,
      seedMediaId: seedMediaId,
      seedTmdbId: seedTmdbId,
      seedAnilistId: seedAnilistId,
      seedMediaType: seedMediaType,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BrowseQueryConfig &&
        other.id == id &&
        other.title == title &&
        other.categorySlug == categorySlug &&
        other.sourceKind == sourceKind &&
        other.mediaType == mediaType &&
        other.sort == sort &&
        other.genre == genre &&
        other.languageCode == languageCode &&
        other.year == year &&
        other.decadeStart == decadeStart &&
        other.minRating == minRating &&
        other.minVoteCount == minVoteCount &&
        other.maxVoteCount == maxVoteCount &&
        other.withStatus == withStatus &&
        other.withType == withType &&
        other.animeSeason == animeSeason &&
        other.animeYear == animeYear &&
        other.animeFormat == animeFormat &&
        other.animeStatus == animeStatus &&
        other.seedMediaId == seedMediaId &&
        other.seedTmdbId == seedTmdbId &&
        other.seedAnilistId == seedAnilistId &&
        other.seedMediaType == seedMediaType;
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    title,
    categorySlug,
    sourceKind,
    mediaType,
    sort,
    genre,
    languageCode,
    year,
    decadeStart,
    minRating,
    minVoteCount,
    maxVoteCount,
    withStatus,
    withType,
    animeSeason,
    animeYear,
    animeFormat,
    animeStatus,
    seedMediaId,
    seedTmdbId,
    seedAnilistId,
    seedMediaType,
  ]);
}

@immutable
class HomeSectionConfig {
  const HomeSectionConfig({
    required this.id,
    required this.title,
    required this.type,
    required this.categoryMode,
    required this.browseQuery,
    this.subtitleBadge,
    this.languageCode,
    this.enabled = true,
  });

  final String id;
  final String title;
  final HomeSectionType type;
  final MediaType categoryMode;
  final BrowseQueryConfig browseQuery;
  final String? subtitleBadge;
  final String? languageCode;
  final bool enabled;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HomeSectionConfig &&
        other.id == id &&
        other.title == title &&
        other.type == type &&
        other.categoryMode == categoryMode &&
        other.browseQuery == browseQuery &&
        other.subtitleBadge == subtitleBadge &&
        other.languageCode == languageCode &&
        other.enabled == enabled;
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    type,
    categoryMode,
    browseQuery,
    subtitleBadge,
    languageCode,
    enabled,
  );
}
