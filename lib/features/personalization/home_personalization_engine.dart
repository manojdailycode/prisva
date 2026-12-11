import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';

@immutable
class UserTasteProfile {
  const UserTasteProfile({
    required this.preferredLanguages,
    required this.topGenres,
    required this.watchedMediaIds,
    this.lastWatchedSeed,
  });

  factory UserTasteProfile.from({
    required ContentPreferencesState contentPrefs,
    required LibraryState library,
    List<MediaItem> catalogPool = const [],
  }) {
    final watchedIds = <String>{
      for (final h in library.history) h.mediaId,
      for (final e in library.entries) e.mediaId,
    };

    final genreCounts = <String, int>{};
    for (final entry in library.entries) {
      for (final g in entry.item.genres) {
        final key = g.trim();
        if (key.isEmpty || key.toLowerCase() == 'local video') continue;
        genreCounts[key] = (genreCounts[key] ?? 0) + 2;
      }
    }
    final byId = {for (final item in catalogPool) item.id: item};
    for (final hist in library.history) {
      final matched = byId[hist.mediaId];
      if (matched != null) {
        for (final g in matched.genres) {
          final key = g.trim();
          if (key.isNotEmpty) {
            genreCounts[key] = (genreCounts[key] ?? 0) + 1;
          }
        }
      }
    }

    final sortedGenres = genreCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    MediaItem? lastSeed;
    for (final hist in library.history) {
      if (hist.mediaId.startsWith('local-')) continue;
      final candidate =
          byId[hist.mediaId] ??
          library.entries
              .where((e) => e.mediaId == hist.mediaId)
              .map((e) => e.item)
              .firstOrNull;
      if (candidate != null &&
          (candidate.tmdbId != null || candidate.anilistId != null)) {
        lastSeed = candidate;
        break;
      }
    }
    lastSeed ??= library.entries
        .where((e) => e.item.tmdbId != null || e.item.anilistId != null)
        .map((e) => e.item)
        .firstOrNull;

    return UserTasteProfile(
      preferredLanguages: contentPrefs.preferredLanguages,
      topGenres: sortedGenres.take(4).map((e) => e.key).toList(),
      watchedMediaIds: watchedIds,
      lastWatchedSeed: lastSeed,
    );
  }

  final List<String> preferredLanguages;
  final List<String> topGenres;
  final Set<String> watchedMediaIds;
  final MediaItem? lastWatchedSeed;
}

/// Pure, testable personalization, hero curation, row config, and deduplication engine.
class HomePersonalizationEngine {
  HomePersonalizationEngine._();

  /// Computes AniList seasonal label & year for a given local date.
  static ({String season, int year, String label}) currentAnimeSeason([
    DateTime? now,
  ]) {
    final dt = now ?? DateTime.now();
    final m = dt.month;
    final String season;
    final String title;
    if (m <= 3) {
      season = 'WINTER';
      title = 'Winter';
    } else if (m <= 6) {
      season = 'SPRING';
      title = 'Spring';
    } else if (m <= 9) {
      season = 'SUMMER';
      title = 'Summer';
    } else {
      season = 'FALL';
      title = 'Fall';
    }
    return (season: season, year: dt.year, label: '$title ${dt.year}');
  }

  static double scoreItem(
    MediaItem item,
    UserTasteProfile profile, {
    DateTime? now,
  }) {
    var score = 0.0;
    final lang = (item.originalLanguage ?? '').trim().toLowerCase();
    final langIndex = profile.preferredLanguages.indexOf(lang);
    if (langIndex >= 0) {
      // Highest priority boost for preferred languages (ranked, never exclusive).
      score += 36.0 - (langIndex * 4.0);
    }

    var genreScore = 0.0;
    final lowerTop = profile.topGenres.map((g) => g.toLowerCase()).toSet();
    for (final g in item.genres) {
      if (lowerTop.contains(g.toLowerCase())) {
        genreScore += 8.0;
      }
    }
    score += math.min(20.0, genreScore);

    final pop = item.popularity ?? 0;
    if (pop > 0) {
      score += math.min(18.0, math.log(pop + 1) * 3.0);
    }

    if (item.rating > 0) {
      score += (item.rating.clamp(0, 10) * 1.4);
    }

    final currentYear = (now ?? DateTime.now()).year;
    if (item.year >= currentYear - 1 && item.year <= currentYear + 1) {
      score += 6.0;
    }

    if (profile.watchedMediaIds.contains(item.id)) {
      // Slight down-rank on pure discovery rows if user already logged/watched it.
      score -= 8.0;
    }
    return score;
  }

  static List<MediaItem> rankForYou(
    List<MediaItem> pool,
    UserTasteProfile profile, {
    DateTime? now,
  }) {
    final sorted = List<MediaItem>.from(pool);
    sorted.sort((a, b) {
      final sa = scoreItem(a, profile, now: now);
      final sb = scoreItem(b, profile, now: now);
      return sb.compareTo(sa);
    });
    return sorted;
  }

  /// Selects 3–5 high-signal Hero Carousel slides balanced across categories in `All` mode.
  static List<MediaItem> buildHeroSlides(
    List<MediaItem> pool, {
    required MediaType mode,
    required UserTasteProfile profile,
    bool includeAdult = false,
    int maxSlides = 5,
  }) {
    final filtered = pool.where((item) {
      if (mode != MediaType.all && item.type != mode) return false;
      if ((item.backdropUrl == null || item.backdropUrl!.isEmpty) &&
          (item.posterUrl == null || item.posterUrl!.isEmpty)) {
        return false;
      }
      if (!includeAdult && item.ageRating == '18+') return false;
      return true;
    }).toList();

    final candidates = filtered.isNotEmpty
        ? filtered
        : pool.where((i) => mode == MediaType.all || i.type == mode).toList();
    if (candidates.isEmpty) return const [];

    final ranked = rankForYou(candidates, profile);
    // Prefer items that actually have widescreen backdrops first.
    ranked.sort((a, b) {
      final hasBdA = (a.backdropUrl?.isNotEmpty ?? false) ? 1 : 0;
      final hasBdB = (b.backdropUrl?.isNotEmpty ?? false) ? 1 : 0;
      if (hasBdA != hasBdB) return hasBdB.compareTo(hasBdA);
      return scoreItem(b, profile).compareTo(scoreItem(a, profile));
    });

    if (mode != MediaType.all) {
      return ranked.take(maxSlides).toList();
    }

    // Balanced diversity across Movies, Series, and Anime in Universal All mode.
    final out = <MediaItem>[];
    final seen = <String>{};
    final movies = ranked.where((i) => i.type == MediaType.movie).iterator;
    final series = ranked.where((i) => i.type == MediaType.series).iterator;
    final anime = ranked.where((i) => i.type == MediaType.anime).iterator;

    void tryAdd(Iterator<MediaItem> it) {
      if (out.length >= maxSlides) return;
      while (it.moveNext()) {
        if (seen.add(it.current.id)) {
          out.add(it.current);
          return;
        }
      }
    }

    for (var round = 0; round < maxSlides; round++) {
      tryAdd(movies);
      tryAdd(series);
      tryAdd(anime);
      if (out.length >= maxSlides) break;
    }
    for (final item in ranked) {
      if (out.length >= maxSlides) break;
      if (seen.add(item.id)) out.add(item);
    }
    return out;
  }

  static List<MediaItem> deriveHiddenGems(
    List<MediaItem> pool, {
    MediaType? typeFilter,
  }) {
    final matches = pool.where((i) {
      if (typeFilter != null && i.type != typeFilter) return false;
      final votes = i.voteCount;
      final ratingOk = i.rating >= 7.3;
      if (votes != null) {
        return ratingOk && votes >= 40 && votes <= 2500;
      }
      final pop = i.popularity ?? 0;
      return ratingOk && pop > 0 && pop < 150;
    }).toList();
    matches.sort((a, b) => b.rating.compareTo(a.rating));
    return matches;
  }

  /// Avoids repeating the same poster in back-to-back shelves while allowing
  /// items to reappear safely after [cooldownRows] shelves if needed.
  static List<MediaItem> deduplicateForRow(
    List<MediaItem> items,
    List<Set<String>> previousRowIds, {
    int cooldownRows = 2,
    int minItemsToKeep = 6,
  }) {
    if (items.length <= minItemsToKeep || previousRowIds.isEmpty) return items;
    final recentIds = <String>{};
    final start = math.max(0, previousRowIds.length - cooldownRows);
    for (var i = start; i < previousRowIds.length; i++) {
      recentIds.addAll(previousRowIds[i]);
    }
    final unique = items.where((i) => !recentIds.contains(i.id)).toList();
    if (unique.length >= minItemsToKeep) return unique;
    final seen = {for (final u in unique) u.id};
    final padded = List<MediaItem>.from(unique);
    for (final item in items) {
      if (padded.length >= minItemsToKeep) break;
      if (seen.add(item.id)) padded.add(item);
    }
    return padded;
  }

  /// Generates category-specific curated Home shelves respecting enabled group toggles.
  static List<HomeSectionConfig> buildHomeSections({
    required MediaType mode,
    required ContentPreferencesState contentPrefs,
    required UserTasteProfile taste,
    required bool hasTmdbKey,
    DateTime? now,
  }) {
    final seasonInfo = currentAnimeSeason(now);
    final langCodes = contentPrefs.preferredLanguages;
    final primaryLang = langCodes.isNotEmpty ? langCodes.first : null;
    final langLabel = contentPrefs.formattedLanguagesSummary();
    final isEnabled = contentPrefs.isSectionEnabled;

    List<HomeSectionConfig> filterEnabled(List<HomeSectionConfig> raw) {
      return raw.where((s) {
        switch (s.type) {
          case HomeSectionType.recommended:
            return isEnabled('for_you');
          case HomeSectionType.popularByLanguage:
            return primaryLang != null && isEnabled('popular_lang');
          case HomeSectionType.becauseYouWatched:
            return taste.lastWatchedSeed != null &&
                isEnabled('because_watched');
          case HomeSectionType.airingThisWeek:
          case HomeSectionType.seasonalAnime:
            return isEnabled('simulcasts');
          case HomeSectionType.topRated:
            return isEnabled('top_rated');
          case HomeSectionType.hiddenGems:
            return isEnabled('hidden_gems');
          case HomeSectionType.upcoming:
            return isEnabled('upcoming');
          case HomeSectionType.newReleases:
            return isEnabled('new_releases');
          case HomeSectionType.trending:
            return isEnabled('trending');
          case HomeSectionType.genreSpotlight:
          case HomeSectionType.completedSeries:
          case HomeSectionType.miniSeries:
          case HomeSectionType.animeMovies:
            return isEnabled('genre_spotlight');
          default:
            return true;
        }
      }).toList();
    }

    switch (mode) {
      case MediaType.movie:
        return filterEnabled([
          HomeSectionConfig(
            id: 'movie_recommended',
            title: 'Recommended For You',
            subtitleBadge: primaryLang != null ? langLabel : null,
            type: HomeSectionType.recommended,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_recommended',
              title: 'Recommended Movies',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
              mediaType: MediaType.movie,
              languageCode: primaryLang,
              genre: taste.topGenres.firstOrNull,
            ),
          ),
          HomeSectionConfig(
            id: 'movie_trending',
            title: 'Trending Movies',
            type: HomeSectionType.trending,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig.fromSlug(
              'movies',
              sectionId: 'movie_trending',
              titleOverride: 'Trending Movies',
            ),
          ),
          if (primaryLang != null)
            HomeSectionConfig(
              id: 'movie_lang',
              title: 'Popular in $langLabel',
              subtitleBadge: primaryLang.toUpperCase(),
              type: HomeSectionType.popularByLanguage,
              categoryMode: MediaType.movie,
              languageCode: primaryLang,
              browseQuery: BrowseQueryConfig.fromSlug(
                'movies',
                sectionId: 'popular_lang',
                languageCode: primaryLang,
                titleOverride: 'Popular in $langLabel',
              ),
            ),
          const HomeSectionConfig(
            id: 'movie_new',
            title: 'New Movie Releases',
            type: HomeSectionType.newReleases,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_new',
              title: 'New Movie Releases',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
              mediaType: MediaType.movie,
              sort: BrowseSortMode.newest,
              minVoteCount: 25,
            ),
          ),
          const HomeSectionConfig(
            id: 'movie_top_rated',
            title: 'Top Rated Cinema',
            type: HomeSectionType.topRated,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_top_rated',
              title: 'Top Rated Cinema',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
              mediaType: MediaType.movie,
              sort: BrowseSortMode.topRated,
              minVoteCount: 500,
              minRating: 7.4,
            ),
          ),
          const HomeSectionConfig(
            id: 'movie_action',
            title: 'Action & Adventure',
            type: HomeSectionType.genreSpotlight,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_action',
              title: 'Action & Adventure Movies',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
              mediaType: MediaType.movie,
              genre: 'Action',
            ),
          ),
          const HomeSectionConfig(
            id: 'movie_thriller',
            title: 'Thriller & Mystery',
            type: HomeSectionType.genreSpotlight,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_thriller',
              title: 'Thriller & Mystery Movies',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
              mediaType: MediaType.movie,
              genre: 'Thriller',
            ),
          ),
          const HomeSectionConfig(
            id: 'movie_hidden_gems',
            title: 'Hidden Gems',
            type: HomeSectionType.hiddenGems,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_hidden_gems',
              title: 'Hidden Movie Gems',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
              mediaType: MediaType.movie,
              sort: BrowseSortMode.topRated,
              minRating: 7.5,
              minVoteCount: 80,
              maxVoteCount: 1500,
            ),
          ),
          const HomeSectionConfig(
            id: 'movie_upcoming',
            title: 'Upcoming Movies',
            type: HomeSectionType.upcoming,
            categoryMode: MediaType.movie,
            browseQuery: BrowseQueryConfig(
              id: 'movie_upcoming',
              title: 'Upcoming Movies',
              categorySlug: 'upcoming',
              sourceKind: BrowseSourceKind.tmdbUpcomingMovie,
              mediaType: MediaType.movie,
              sort: BrowseSortMode.upcoming,
            ),
          ),
        ]);

      case MediaType.series:
        return filterEnabled([
          const HomeSectionConfig(
            id: 'series_new_episodes',
            title: 'New Episodes This Week',
            type: HomeSectionType.airingThisWeek,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_new_episodes',
              title: 'New Episodes This Week',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbOnTheAirTv,
              mediaType: MediaType.series,
            ),
          ),
          HomeSectionConfig(
            id: 'series_popular',
            title: 'Popular TV Series',
            type: HomeSectionType.trending,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig.fromSlug(
              'series',
              sectionId: 'series_popular',
              titleOverride: 'Popular TV Series',
            ),
          ),
          HomeSectionConfig(
            id: 'series_recommended',
            title: 'Recommended Series',
            subtitleBadge: primaryLang != null ? langLabel : null,
            type: HomeSectionType.recommended,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_recommended',
              title: 'Recommended Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              languageCode: primaryLang,
              genre: taste.topGenres.firstOrNull,
            ),
          ),
          if (primaryLang != null)
            HomeSectionConfig(
              id: 'series_lang',
              title: 'Popular in $langLabel',
              subtitleBadge: primaryLang.toUpperCase(),
              type: HomeSectionType.popularByLanguage,
              categoryMode: MediaType.series,
              languageCode: primaryLang,
              browseQuery: BrowseQueryConfig.fromSlug(
                'series',
                sectionId: 'popular_lang',
                languageCode: primaryLang,
                titleOverride: 'Series in $langLabel',
              ),
            ),
          const HomeSectionConfig(
            id: 'series_airing',
            title: 'Currently Airing',
            type: HomeSectionType.newReleases,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_airing',
              title: 'Currently Airing Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              withStatus: '0',
            ),
          ),
          const HomeSectionConfig(
            id: 'series_top_rated',
            title: 'Top Rated Series',
            type: HomeSectionType.topRated,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_top_rated',
              title: 'Top Rated Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              sort: BrowseSortMode.topRated,
              minVoteCount: 300,
              minRating: 7.5,
            ),
          ),
          const HomeSectionConfig(
            id: 'series_completed',
            title: 'Binge-Ready Complete Series',
            type: HomeSectionType.completedSeries,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_completed',
              title: 'Complete TV Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              sort: BrowseSortMode.topRated,
              withStatus: '3',
              minVoteCount: 250,
            ),
          ),
          const HomeSectionConfig(
            id: 'series_mini',
            title: 'Mini Series',
            type: HomeSectionType.miniSeries,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_mini',
              title: 'Mini Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              sort: BrowseSortMode.topRated,
              withType: '2',
              minVoteCount: 100,
            ),
          ),
          const HomeSectionConfig(
            id: 'series_crime',
            title: 'Crime & Thriller Series',
            type: HomeSectionType.genreSpotlight,
            categoryMode: MediaType.series,
            browseQuery: BrowseQueryConfig(
              id: 'series_crime',
              title: 'Crime & Thriller Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              genre: 'Crime',
            ),
          ),
        ]);

      case MediaType.anime:
        return filterEnabled([
          const HomeSectionConfig(
            id: 'anime_simulcasts',
            title: 'Simulcasts — Airing This Week',
            type: HomeSectionType.airingThisWeek,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig(
              id: 'anime_simulcasts',
              title: 'Simulcasts — Airing This Week',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeStatus: 'RELEASING',
            ),
          ),
          HomeSectionConfig(
            id: 'anime_season',
            title: 'Popular This Season',
            subtitleBadge: seasonInfo.label,
            type: HomeSectionType.seasonalAnime,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig(
              id: 'anime_season',
              title: '${seasonInfo.label} Anime',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeSeason: seasonInfo.season,
              animeYear: seasonInfo.year,
            ),
          ),
          HomeSectionConfig(
            id: 'anime_trending',
            title: 'Trending Anime',
            type: HomeSectionType.trending,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig.fromSlug(
              'anime',
              sectionId: 'anime_trending',
              titleOverride: 'Trending Anime',
            ),
          ),
          const HomeSectionConfig(
            id: 'anime_top_rated',
            title: 'Top Rated Anime',
            type: HomeSectionType.topRated,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig(
              id: 'anime_top_rated',
              title: 'Top Rated Anime',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              sort: BrowseSortMode.topRated,
              minVoteCount: 10000,
            ),
          ),
          HomeSectionConfig(
            id: 'anime_action',
            title: 'Action & Adventure',
            type: HomeSectionType.genreSpotlight,
            categoryMode: MediaType.anime,
            browseQuery: const BrowseQueryConfig(
              id: 'anime_action',
              title: 'Action Anime',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              genre: 'Action',
            ),
          ),
          const HomeSectionConfig(
            id: 'anime_movies',
            title: 'Popular Anime Movies',
            type: HomeSectionType.animeMovies,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig(
              id: 'anime_movies',
              title: 'Popular Anime Movies',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeFormat: 'MOVIE',
            ),
          ),
          const HomeSectionConfig(
            id: 'anime_upcoming',
            title: 'Upcoming Anime',
            type: HomeSectionType.upcoming,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig(
              id: 'anime_upcoming',
              title: 'Upcoming Anime',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              sort: BrowseSortMode.upcoming,
              animeStatus: 'NOT_YET_RELEASED',
            ),
          ),
          const HomeSectionConfig(
            id: 'anime_hidden_gems',
            title: 'Hidden Anime Gems',
            type: HomeSectionType.hiddenGems,
            categoryMode: MediaType.anime,
            browseQuery: BrowseQueryConfig(
              id: 'anime_hidden_gems',
              title: 'Hidden Anime Gems',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              sort: BrowseSortMode.topRated,
              minRating: 7.7,
            ),
          ),
        ]);

      case MediaType.all:
      case MediaType.local:
        final seed = taste.lastWatchedSeed;
        return filterEnabled([
          HomeSectionConfig(
            id: 'all_for_you',
            title: 'Your Next Watch',
            subtitleBadge: primaryLang != null ? langLabel : null,
            type: HomeSectionType.recommended,
            categoryMode: MediaType.all,
            browseQuery: BrowseQueryConfig(
              id: 'all_for_you',
              title: 'Your Next Watch',
              categorySlug: 'all',
              sourceKind: BrowseSourceKind.mixedTrending,
              languageCode: primaryLang,
            ),
          ),
          if (hasTmdbKey && primaryLang != null)
            HomeSectionConfig(
              id: 'all_lang',
              title: 'Popular in $langLabel',
              subtitleBadge: primaryLang.toUpperCase(),
              type: HomeSectionType.popularByLanguage,
              categoryMode: MediaType.all,
              languageCode: primaryLang,
              browseQuery: BrowseQueryConfig.fromSlug(
                'movies',
                sectionId: 'popular_lang',
                languageCode: primaryLang,
                titleOverride: 'Popular in $langLabel',
              ),
            ),
          if (hasTmdbKey)
            HomeSectionConfig(
              id: 'all_movies',
              title: 'Trending Movies',
              type: HomeSectionType.trending,
              categoryMode: MediaType.all,
              browseQuery: BrowseQueryConfig.fromSlug(
                'movies',
                titleOverride: 'Trending Movies',
              ),
            ),
          if (hasTmdbKey)
            const HomeSectionConfig(
              id: 'all_new_episodes',
              title: 'New Episodes This Week',
              type: HomeSectionType.airingThisWeek,
              categoryMode: MediaType.all,
              browseQuery: BrowseQueryConfig(
                id: 'all_new_episodes',
                title: 'New Episodes This Week',
                categorySlug: 'series',
                sourceKind: BrowseSourceKind.tmdbOnTheAirTv,
                mediaType: MediaType.series,
              ),
            ),
          if (hasTmdbKey)
            HomeSectionConfig(
              id: 'all_series',
              title: 'Top TV Series',
              type: HomeSectionType.trending,
              categoryMode: MediaType.all,
              browseQuery: BrowseQueryConfig.fromSlug(
                'series',
                titleOverride: 'Top TV Series',
              ),
            ),
          const HomeSectionConfig(
            id: 'all_simulcasts',
            title: 'Simulcasts — Airing This Week',
            type: HomeSectionType.airingThisWeek,
            categoryMode: MediaType.all,
            browseQuery: BrowseQueryConfig(
              id: 'all_simulcasts',
              title: 'Simulcasts — Airing This Week',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeStatus: 'RELEASING',
            ),
          ),
          HomeSectionConfig(
            id: 'all_anime',
            title: 'Airing & Trending Anime',
            type: HomeSectionType.trending,
            categoryMode: MediaType.all,
            browseQuery: BrowseQueryConfig.fromSlug(
              'anime',
              titleOverride: 'Airing & Trending Anime',
            ),
          ),
          if (seed != null)
            HomeSectionConfig(
              id: 'all_because_${seed.id}',
              title: 'Because You Watched ${seed.title}',
              type: HomeSectionType.becauseYouWatched,
              categoryMode: MediaType.all,
              browseQuery: BrowseQueryConfig(
                id: 'all_because_${seed.id}',
                title: 'Because You Watched ${seed.title}',
                categorySlug: seed.type == MediaType.anime
                    ? 'anime'
                    : (seed.type == MediaType.series ? 'series' : 'movies'),
                sourceKind: seed.type == MediaType.anime
                    ? BrowseSourceKind.anilistRecommendations
                    : BrowseSourceKind.tmdbRecommendations,
                mediaType: seed.type,
                seedMediaId: seed.id,
                seedTmdbId: seed.tmdbId,
                seedAnilistId: seed.anilistId,
                seedMediaType: seed.type,
              ),
            ),
          if (hasTmdbKey)
            const HomeSectionConfig(
              id: 'all_top_rated',
              title: 'Top Rated Cinema',
              type: HomeSectionType.topRated,
              categoryMode: MediaType.all,
              browseQuery: BrowseQueryConfig(
                id: 'all_top_rated',
                title: 'Top Rated Cinema',
                categorySlug: 'movies',
                sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
                mediaType: MediaType.movie,
                sort: BrowseSortMode.topRated,
                minVoteCount: 500,
              ),
            ),
          HomeSectionConfig(
            id: 'all_upcoming',
            title: 'Upcoming Releases',
            type: HomeSectionType.upcoming,
            categoryMode: MediaType.all,
            browseQuery: BrowseQueryConfig.fromSlug(
              'upcoming',
              titleOverride: 'Upcoming Releases',
            ),
          ),
        ]);
    }
  }
}
