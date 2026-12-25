import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Live TMDB v3/v4 client supporting Direct TLS and Custom Cloudflare HTTPS Proxy.
class TmdbMetadataService {
  TmdbMetadataService(this._client);

  final ResilientDioClient _client;

  Future<List<MediaItem>> fetchTrendingAndUpcoming({
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
    bool includeAdult = false,
  }) async {
    if (!PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) {
      return const [];
    }

    try {
      final trendingFuture = _get(
        'trending/all/day',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {
          'language': language,
          'include_adult': includeAdult.toString(),
        },
      );
      final trendingTvFuture = _get(
        'trending/tv/day',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {
          'language': language,
          'include_adult': includeAdult.toString(),
        },
      );
      final upcomingFuture = _get(
        'movie/upcoming',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {'language': language, 'page': '1'},
      );

      final responses = await Future.wait([
        trendingFuture,
        trendingTvFuture,
        upcomingFuture,
      ]);
      final seen = <String>{};
      final items = <MediaItem>[];

      for (final raw in responses) {
        final results = raw['results'];
        if (results is! List) continue;
        for (final entry in results) {
          if (entry is! Map<String, dynamic>) continue;
          final parsed = _mapSummary(entry, proxyUrl: proxyUrl);
          if (parsed != null && seen.add(parsed.id)) {
            items.add(parsed);
          }
        }
      }
      PrisvaLogger.log('TMDB', 'Fetched ${items.length} live catalog items');
      return items;
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Trending fetch failed cleanly', e);
      return const [];
    }
  }

  Future<List<MediaItem>> searchMulti({
    required String query,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
    bool includeAdult = false,
    CancelToken? cancelToken,
    bool throwOnNetworkError = false,
  }) async {
    if (query.trim().isEmpty ||
        !PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) {
      return const [];
    }
    try {
      final data = await _get(
        'search/multi',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        cancelToken: cancelToken,
        params: {
          'query': query.trim(),
          'language': language,
          'include_adult': includeAdult.toString(),
        },
      );
      final results = data['results'];
      if (results is! List) return const [];
      return results
          .whereType<Map<String, dynamic>>()
          .map((m) => _mapSummary(m, proxyUrl: proxyUrl))
          .whereType<MediaItem>()
          .toList();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      PrisvaLogger.error('TMDB', 'Search failed', e);
      if (throwOnNetworkError) rethrow;
      return const [];
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Search failed', e);
      if (throwOnNetworkError) rethrow;
      return const [];
    }
  }

  Future<MediaDetailBundle?> fetchMediaDetail({
    required MediaItem baseItem,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
    int season = 1,
  }) async {
    final tmdbId = baseItem.tmdbId ?? _extractNumericId(baseItem.id);
    if (tmdbId == null || !PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) {
      return null;
    }
    final isSeries = baseItem.type == MediaType.series;
    final endpoint = isSeries ? 'tv/$tmdbId' : 'movie/$tmdbId';

    try {
      final data = await _get(
        endpoint,
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {
          'language': language,
          'append_to_response':
              'credits,videos,recommendations,similar,external_ids',
        },
      );
      if (data.isEmpty) return null;

      final credits = data['credits'] as Map<String, dynamic>? ?? const {};
      final castList = _mapCredits(credits, proxyUrl: proxyUrl);
      final trailer = _extractTrailer(data['videos'] as Map<String, dynamic>?);
      final recsRaw =
          (data['recommendations'] as Map<String, dynamic>?)?['results']
              as List? ??
          const [];
      final similarRaw =
          (data['similar'] as Map<String, dynamic>?)?['results'] as List? ??
          const [];
      final sourceRecs = recsRaw.isNotEmpty ? recsRaw : similarRaw;
      final recommendations = sourceRecs
          .whereType<Map<String, dynamic>>()
          .map((m) => _mapSummary(m, proxyUrl: proxyUrl))
          .whereType<MediaItem>()
          .take(9)
          .toList();

      List<EpisodeItem> episodes = const [];
      List<int> seasons = const [1];
      if (isSeries) {
        final rawSeasons = data['seasons'] as List? ?? const [];
        seasons = rawSeasons
            .whereType<Map<String, dynamic>>()
            .map((s) => s['season_number'] as int?)
            .whereType<int>()
            .where((n) => n > 0)
            .toList();
        if (seasons.isEmpty) seasons = const [1];

        final targetSeason = seasons.contains(season) ? season : seasons.first;
        episodes = await fetchTvSeasonEpisodes(
          tvId: tmdbId,
          seasonNumber: targetSeason,
          apiKey: apiKey,
          proxyUrl: proxyUrl,
          language: language,
        );
      }

      final nextEp = data['next_episode_to_air'] as Map<String, dynamic>?;
      final nextEpDate = DateTime.tryParse(
        nextEp?['air_date'] as String? ?? '',
      );
      final nextEpLabel = nextEp != null && nextEpDate != null
          ? 'S${nextEp['season_number']} · E${nextEp['episode_number']} airs ${_shortMonthDay(nextEpDate)}'
          : null;

      final collection = data['belongs_to_collection'] as Map<String, dynamic>?;
      final externalIds = data['external_ids'] as Map<String, dynamic>?;
      final rawImdbId = externalIds?['imdb_id']?.toString().trim() ?? '';
      final imdbId = RegExp(r'^tt\d+$').hasMatch(rawImdbId)
          ? rawImdbId
          : baseItem.imdbId;
      final updatedItem = baseItem.copyWith().copyWith();
      final merged = MediaItem(
        id: baseItem.id,
        tmdbId: tmdbId,
        imdbId: imdbId,
        type: baseItem.type,
        title: PrisvaSecurityGuard.sanitizeText(
          (data['title'] ?? data['name'] ?? baseItem.title).toString(),
          maxLength: 140,
        ),
        year: baseItem.year,
        rating: ((data['vote_average'] as num?)?.toDouble() ?? baseItem.rating),
        genres: (data['genres'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((g) => g['name']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .take(3)
            .toList(),
        qualityBadge: updatedItem.qualityBadge,
        accentColors: baseItem.accentColors,
        durationLabel: isSeries
            ? '${seasons.length} Seasons'
            : _formatRuntime(data['runtime'] as int?),
        releaseDate:
            DateTime.tryParse(
              (data['release_date'] ?? data['first_air_date'] ?? '').toString(),
            ) ??
            baseItem.releaseDate,
        nextEpisodeDate: nextEpDate,
        nextEpisodeLabel: nextEpLabel,
        synopsis: PrisvaSecurityGuard.sanitizeText(
          (data['overview'] ?? baseItem.synopsis).toString(),
          maxLength: 900,
        ),
        posterUrl: MetadataCredentialsController.buildTmdbImageUrl(
          data['poster_path'] as String?,
          size: 'w500',
          proxyUrl: proxyUrl,
        ),
        backdropUrl: MetadataCredentialsController.buildTmdbImageUrl(
          data['backdrop_path'] as String?,
          size: 'w1280',
          proxyUrl: proxyUrl,
        ),
        trailerKey: trailer?.key,
        sourceLabel: proxyUrl.trim().isNotEmpty ? 'TMDB Proxy' : 'TMDB Live',
      );

      return MediaDetailBundle(
        item: merged,
        collectionId: collection?['id'] as int?,
        collectionTitle: collection?['name'] as String?,
        collectionSubtitle: collection != null ? 'Franchise Collection' : null,
        collectionPosterUrl: MetadataCredentialsController.buildTmdbImageUrl(
          collection?['poster_path'] as String?,
          size: 'w342',
          proxyUrl: proxyUrl,
        ),
        cast: castList,
        episodes: episodes,
        seasons: seasons,
        recommendations: recommendations,
        trailerYouTubeId: trailer?.key,
        trailerTitle: trailer?.name,
      );
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Detail fetch failed', e);
      return null;
    }
  }

  Future<List<EpisodeItem>> fetchTvSeasonEpisodes({
    required int tvId,
    required int seasonNumber,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
  }) async {
    if (!PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) return const [];
    try {
      final seasonJson = await _get(
        'tv/$tvId/season/$seasonNumber',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {'language': language},
      );
      final epsRaw = seasonJson['episodes'] as List? ?? const [];
      return epsRaw.whereType<Map<String, dynamic>>().map((ep) {
        final airDate = DateTime.tryParse(ep['air_date'] as String? ?? '');
        return EpisodeItem(
          id: 'tmdb-ep-${ep['id']}',
          seasonNumber: ep['season_number'] as int? ?? seasonNumber,
          episodeNumber: ep['episode_number'] as int? ?? 1,
          title: PrisvaSecurityGuard.sanitizeText(
            ep['name'] as String? ?? 'Episode ${ep['episode_number']}',
            maxLength: 120,
          ),
          summary: PrisvaSecurityGuard.sanitizeText(
            ep['overview'] as String? ?? '',
            maxLength: 320,
          ),
          runtimeMinutes: (ep['runtime'] as int?) ?? 44,
          airDate: airDate,
          stillUrl: MetadataCredentialsController.buildTmdbImageUrl(
            ep['still_path'] as String?,
            size: 'w500',
            proxyUrl: proxyUrl,
          ),
        );
      }).toList();
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Season fetch failed', e);
      return const [];
    }
  }

  Future<CollectionDetail?> fetchCollectionDetail({
    required int collectionId,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
  }) async {
    if (!PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) return null;
    try {
      final data = await _get(
        'collection/$collectionId',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {'language': language},
      );
      if (data.isEmpty) return null;
      final rawParts = data['parts'] as List? ?? const [];
      final parts =
          rawParts
              .whereType<Map<String, dynamic>>()
              .map(
                (m) => _mapSummary({
                  'media_type': 'movie',
                  ...m,
                }, proxyUrl: proxyUrl),
              )
              .whereType<MediaItem>()
              .toList()
            ..sort((a, b) => a.year.compareTo(b.year));

      return CollectionDetail(
        id: collectionId,
        name: PrisvaSecurityGuard.sanitizeText(
          (data['name'] ?? 'Collection').toString(),
          maxLength: 120,
        ),
        overview: PrisvaSecurityGuard.sanitizeText(
          (data['overview'] ?? '').toString(),
          maxLength: 800,
        ),
        posterUrl: MetadataCredentialsController.buildTmdbImageUrl(
          data['poster_path'] as String?,
          size: 'w500',
          proxyUrl: proxyUrl,
        ),
        backdropUrl: MetadataCredentialsController.buildTmdbImageUrl(
          data['backdrop_path'] as String?,
          size: 'w1280',
          proxyUrl: proxyUrl,
        ),
        parts: parts,
      );
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Collection fetch failed', e);
      return null;
    }
  }

  Future<CastPerson?> fetchPersonDetail({
    required int personId,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
  }) async {
    if (!PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) return null;
    try {
      final data = await _get(
        'person/$personId',
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {
          'language': language,
          'append_to_response': 'combined_credits',
        },
      );
      if (data.isEmpty) return null;

      final combined =
          data['combined_credits'] as Map<String, dynamic>? ?? const {};
      final rawWorks = [
        ...(combined['cast'] as List? ?? const []),
        ...(combined['crew'] as List? ?? const []),
      ];
      final seenWork = <String>{};
      final works = <PersonWork>[];
      for (final w in rawWorks.whereType<Map<String, dynamic>>()) {
        final mediaTypeStr = w['media_type']?.toString() ?? 'movie';
        if (mediaTypeStr != 'movie' && mediaTypeStr != 'tv') continue;
        final workId = 'tmdb-$mediaTypeStr-${w['id']}';
        if (!seenWork.add(workId)) continue;
        final dateStr = (w['release_date'] ?? w['first_air_date'] ?? '')
            .toString();
        final year = int.tryParse(dateStr.split('-').first) ?? 2024;
        works.add(
          PersonWork(
            mediaId: workId,
            title: PrisvaSecurityGuard.sanitizeText(
              (w['title'] ?? w['name'] ?? 'Untitled').toString(),
              maxLength: 100,
            ),
            roleLabel: PrisvaSecurityGuard.sanitizeText(
              (w['character'] ?? w['job'] ?? 'Cast').toString(),
              maxLength: 60,
            ),
            year: year,
            type: mediaTypeStr == 'tv' ? MediaType.series : MediaType.movie,
            posterUrl: MetadataCredentialsController.buildTmdbImageUrl(
              w['poster_path'] as String?,
              size: 'w342',
              proxyUrl: proxyUrl,
            ),
          ),
        );
      }
      works.sort((a, b) => b.year.compareTo(a.year));

      final birthDate = (data['birthday'] ?? '').toString();
      final birthPlace = (data['place_of_birth'] ?? '').toString();
      final birthInfo = [
        if (birthDate.isNotEmpty) 'Born $birthDate',
        if (birthPlace.isNotEmpty) birthPlace,
      ].join(' · ');

      return CastPerson(
        id: 'tmdb-person-$personId',
        name: PrisvaSecurityGuard.sanitizeText(
          (data['name'] ?? '').toString(),
          maxLength: 100,
        ),
        role: (data['known_for_department'] ?? 'Filmography').toString(),
        department: (data['known_for_department'] ?? 'Acting').toString(),
        imageUrl: MetadataCredentialsController.buildTmdbImageUrl(
          data['profile_path'] as String?,
          size: 'w342',
          proxyUrl: proxyUrl,
        ),
        birthInfo: birthInfo,
        bio: PrisvaSecurityGuard.sanitizeText(
          (data['biography'] ?? '').toString(),
          maxLength: 900,
        ),
        filmography: works.take(16).toList(),
      );
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Person fetch failed', e);
      return null;
    }
  }

  Future<Map<String, dynamic>> _get(
    String path, {
    required String apiKey,
    required String proxyUrl,
    Map<String, String>? params,
    CancelToken? cancelToken,
  }) async {
    final base = MetadataCredentialsController.buildTmdbApiBase(proxyUrl);
    final isV4 = PrisvaSecurityGuard.isTmdbV4Token(apiKey);
    final query = <String, String>{...?params};
    if (!isV4) {
      query['api_key'] = apiKey;
    }
    final cleanBase = base.path.endsWith('/') ? base.path : '${base.path}/';
    final uri = base.replace(path: '$cleanBase$path', queryParameters: query);
    final response = await _client.getJson(
      uri,
      headers: isV4 ? {'Authorization': 'Bearer $apiKey'} : null,
      cancelToken: cancelToken,
    );
    if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
      return response.data as Map<String, dynamic>;
    }
    return const <String, dynamic>{};
  }

  MediaItem? _mapSummary(Map<String, dynamic> raw, {required String proxyUrl}) {
    final idNum = raw['id'] as int?;
    if (idNum == null) return null;
    final mediaTypeRaw =
        (raw['media_type'] as String?) ??
        (raw.containsKey('first_air_date') ? 'tv' : 'movie');
    if (mediaTypeRaw != 'movie' && mediaTypeRaw != 'tv') return null;

    final type = mediaTypeRaw == 'tv' ? MediaType.series : MediaType.movie;
    final title = PrisvaSecurityGuard.sanitizeText(
      (raw['title'] ?? raw['name'] ?? '').toString(),
      maxLength: 120,
    );
    if (title.isEmpty) return null;

    final dateStr = (raw['release_date'] ?? raw['first_air_date'] ?? '')
        .toString();
    final releaseDate = DateTime.tryParse(dateStr);
    final year = releaseDate?.year ?? 2025;
    final rating = (raw['vote_average'] as num?)?.toDouble() ?? 0.0;

    final genres = _mapGenreIds(raw['genre_ids'] as List?, type);

    return MediaItem(
      id: 'tmdb-$mediaTypeRaw-$idNum',
      tmdbId: idNum,
      title: title,
      type: type,
      year: year,
      rating: rating,
      genres: genres,
      qualityBadge: rating >= 7.8 ? '4K HDR' : '4K',
      accentColors: const [Color(0xFF2B2836), Color(0xFF121216)],
      releaseDate: releaseDate,
      synopsis: PrisvaSecurityGuard.sanitizeText(
        (raw['overview'] ?? '').toString(),
        maxLength: 600,
      ),
      posterUrl: MetadataCredentialsController.buildTmdbImageUrl(
        raw['poster_path'] as String?,
        size: 'w500',
        proxyUrl: proxyUrl,
      ),
      backdropUrl: MetadataCredentialsController.buildTmdbImageUrl(
        raw['backdrop_path'] as String?,
        size: 'w1280',
        proxyUrl: proxyUrl,
      ),
      originalLanguage: (raw['original_language'] as String?)
          ?.trim()
          .toLowerCase(),
      popularity: (raw['popularity'] as num?)?.toDouble(),
      voteCount: (raw['vote_count'] as num?)?.toInt(),
      sourceLabel: proxyUrl.trim().isNotEmpty ? 'TMDB Proxy' : 'TMDB Live',
    );
  }

  /// Paginated live discovery endpoint supporting Trending, Discover filters
  /// (language, genre, year, decade, minRating, voteCount, airing status),
  /// Upcoming, On-the-Air, and per-title Recommendations.
  Future<PaginatedMediaPage> discoverCatalogPage({
    required BrowseQueryConfig query,
    required String apiKey,
    int page = 1,
    String proxyUrl = '',
    String language = 'en-US',
    bool includeAdult = false,
  }) async {
    if (!PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) {
      return PaginatedMediaPage(items: const [], page: page, hasMore: false);
    }
    try {
      final path = switch (query.sourceKind) {
        BrowseSourceKind.tmdbUpcomingMovie => 'movie/upcoming',
        BrowseSourceKind.tmdbOnTheAirTv => 'tv/on_the_air',
        BrowseSourceKind.tmdbRecommendations =>
          '${query.seedMediaType == MediaType.series ? 'tv' : 'movie'}/${query.seedTmdbId ?? 0}/recommendations',
        BrowseSourceKind.tmdbDiscoverTv =>
          _hasDiscoverFilters(query) ? 'discover/tv' : 'trending/tv/day',
        BrowseSourceKind.tmdbDiscoverMovie =>
          _hasDiscoverFilters(query) ? 'discover/movie' : 'trending/movie/day',
        _ => _hasDiscoverFilters(query) ? 'discover/movie' : 'trending/all/day',
      };

      final isTv =
          query.mediaType == MediaType.series ||
          path.contains('/tv') ||
          path.startsWith('tv/');
      final todayStr = DateTime.now().toIso8601String().split('T').first;
      final sortBy = switch (query.sort) {
        BrowseSortMode.topRated => 'vote_average.desc',
        BrowseSortMode.newest =>
          isTv ? 'first_air_date.desc' : 'primary_release_date.desc',
        BrowseSortMode.upcoming =>
          isTv ? 'first_air_date.asc' : 'primary_release_date.asc',
        BrowseSortMode.trending => 'popularity.desc',
      };

      final genreId = _genreNameToTmdbId(query.genre, isTv: isTv);
      final params = <String, String>{
        'language': language,
        'page': '$page',
        'include_adult': includeAdult.toString(),
        if (path.startsWith('discover/')) 'sort_by': sortBy,
        if (path.startsWith('discover/') && genreId != null)
          'with_genres': genreId,
        if (path.startsWith('discover/') &&
            query.languageCode != null &&
            query.languageCode!.isNotEmpty)
          'with_original_language': query.languageCode!,
        if (path.startsWith('discover/') && query.year != null)
          (isTv ? 'first_air_date_year' : 'primary_release_year'):
              '${query.year}',
        if (path.startsWith('discover/') &&
            query.year == null &&
            query.decadeStart != null) ...{
          (isTv ? 'first_air_date.gte' : 'primary_release_date.gte'):
              '${query.decadeStart}-01-01',
          (isTv ? 'first_air_date.lte' : 'primary_release_date.lte'):
              '${query.decadeStart! + 9}-12-31',
        },
        if (path.startsWith('discover/') && query.minRating != null)
          'vote_average.gte': query.minRating!.toStringAsFixed(1),
        if (path.startsWith('discover/') &&
            (query.minVoteCount != null ||
                query.sort == BrowseSortMode.topRated))
          'vote_count.gte':
              '${query.minVoteCount ?? (query.sort == BrowseSortMode.topRated ? 200 : 20)}',
        if (path.startsWith('discover/') && query.maxVoteCount != null)
          'vote_count.lte': '${query.maxVoteCount}',
        if (path.startsWith('discover/') && query.sort == BrowseSortMode.newest)
          (isTv ? 'first_air_date.lte' : 'primary_release_date.lte'): todayStr,
        if (path.startsWith('discover/') &&
            query.sort == BrowseSortMode.upcoming)
          (isTv ? 'first_air_date.gte' : 'primary_release_date.gte'): todayStr,
        if (path.startsWith('discover/') && query.withStatus != null)
          'with_status': query.withStatus!,
        if (path.startsWith('discover/') && query.withType != null)
          'with_type': query.withType!,
      };

      final data = await _get(
        path,
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: params,
      );
      final rawResults = data['results'] as List? ?? const [];
      final seen = <String>{};
      final items = <MediaItem>[];
      for (final entry in rawResults.whereType<Map<String, dynamic>>()) {
        final mapped = _mapSummary(entry, proxyUrl: proxyUrl);
        if (mapped != null && seen.add(mapped.id)) {
          if (query.sort == BrowseSortMode.upcoming &&
              mapped.releaseDate != null &&
              !mapped.isUpcoming()) {
            continue;
          }
          items.add(mapped);
        }
      }
      final currentPage = (data['page'] as num?)?.toInt() ?? page;
      final totalPages = ((data['total_pages'] as num?)?.toInt() ?? 1).clamp(
        1,
        500,
      );
      return PaginatedMediaPage(
        items: items,
        page: currentPage,
        totalPages: totalPages,
        hasMore: currentPage < totalPages && items.isNotEmpty,
      );
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Paginated discover failed', e);
      return PaginatedMediaPage(items: const [], page: page, hasMore: false);
    }
  }

  static bool _hasDiscoverFilters(BrowseQueryConfig q) {
    return q.sort != BrowseSortMode.trending ||
        (q.genre != null && q.genre!.isNotEmpty) ||
        (q.languageCode != null && q.languageCode!.isNotEmpty) ||
        q.year != null ||
        q.decadeStart != null ||
        q.minRating != null ||
        q.minVoteCount != null ||
        q.maxVoteCount != null ||
        q.withStatus != null ||
        q.withType != null;
  }

  static String? _genreNameToTmdbId(String? rawGenre, {required bool isTv}) {
    if (rawGenre == null || rawGenre.trim().isEmpty) return null;
    final key = rawGenre.trim().toLowerCase();
    return switch (key) {
      'action' || 'action & adventure' => isTv ? '10759' : '28',
      'adventure' => isTv ? '10759' : '12',
      'animation' => '16',
      'comedy' => '35',
      'crime' => '80',
      'documentary' => '99',
      'drama' => '18',
      'family' => '10751',
      'fantasy' => isTv ? '10765' : '14',
      'horror' => '27',
      'mystery' => '9648',
      'romance' => '10749',
      'sci-fi' || 'science fiction' => isTv ? '10765' : '878',
      'thriller' => isTv ? '9648' : '53',
      'war' => isTv ? '10768' : '10752',
      _ => null,
    };
  }

  /// Discovers real live TMDB titles for Search Mood & Genre Bento cards.
  Future<List<MediaItem>> discoverByGenreOrPreset({
    required String preset,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
    bool includeAdult = false,
  }) async {
    if (!PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) return const [];
    final key = preset.toLowerCase();
    try {
      Map<String, dynamic> movieRes = const {};
      Map<String, dynamic> tvRes = const {};

      if (key.contains('4k') || key.contains('top')) {
        final responses = await Future.wait([
          _get(
            'movie/top_rated',
            apiKey: apiKey,
            proxyUrl: proxyUrl,
            params: {'language': language, 'page': '1'},
          ),
          _get(
            'tv/top_rated',
            apiKey: apiKey,
            proxyUrl: proxyUrl,
            params: {'language': language, 'page': '1'},
          ),
        ]);
        movieRes = responses[0];
        tvRes = responses[1];
      } else {
        final movieGenre = switch (key) {
          'sci-fi' => '878',
          'thriller' => '53',
          'action' => '28',
          _ => '18',
        };
        final tvGenre = switch (key) {
          'sci-fi' => '10765',
          'thriller' => '9648',
          'action' => '10759',
          _ => '18',
        };
        final responses = await Future.wait([
          _get(
            'discover/movie',
            apiKey: apiKey,
            proxyUrl: proxyUrl,
            params: {
              'language': language,
              'with_genres': movieGenre,
              'sort_by': 'popularity.desc',
              'include_adult': includeAdult.toString(),
            },
          ),
          _get(
            'discover/tv',
            apiKey: apiKey,
            proxyUrl: proxyUrl,
            params: {
              'language': language,
              'with_genres': tvGenre,
              'sort_by': 'popularity.desc',
              'include_adult': includeAdult.toString(),
            },
          ),
        ]);
        movieRes = responses[0];
        tvRes = responses[1];
      }

      final seen = <String>{};
      final items = <MediaItem>[];
      for (final rawMap in [movieRes, tvRes]) {
        final results = rawMap['results'] as List? ?? const [];
        for (final entry in results.whereType<Map<String, dynamic>>()) {
          final parsed = _mapSummary(entry, proxyUrl: proxyUrl);
          if (parsed != null && seen.add(parsed.id)) {
            items.add(parsed);
          }
        }
      }
      return items;
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Discover genre failed', e);
      return const [];
    }
  }

  static List<String> _mapGenreIds(List<dynamic>? rawIds, MediaType type) {
    const tmdbGenres = <int, String>{
      28: 'Action',
      12: 'Adventure',
      16: 'Animation',
      35: 'Comedy',
      80: 'Crime',
      99: 'Documentary',
      18: 'Drama',
      10751: 'Family',
      14: 'Fantasy',
      36: 'History',
      27: 'Horror',
      10402: 'Music',
      9648: 'Mystery',
      10749: 'Romance',
      878: 'Sci-Fi',
      53: 'Thriller',
      10752: 'War',
      37: 'Western',
      10759: 'Action',
      10765: 'Sci-Fi',
    };
    final mapped = (rawIds ?? const [])
        .whereType<int>()
        .map((id) => tmdbGenres[id])
        .whereType<String>()
        .toSet()
        .take(3)
        .toList();
    if (mapped.isNotEmpty) return mapped;
    return [type == MediaType.series ? 'Series' : 'Cinema'];
  }

  List<CastPerson> _mapCredits(
    Map<String, dynamic> credits, {
    required String proxyUrl,
  }) {
    final people = <CastPerson>[];
    final allCrew = (credits['crew'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    var directors = allCrew.where((c) => c['job'] == 'Director').take(2);
    if (directors.isEmpty) {
      directors = allCrew
          .where(
            (c) =>
                c['job'] == 'Writer' ||
                c['job'] == 'Screenplay' ||
                c['job'] == 'Producer',
          )
          .take(2);
    }
    for (final c in directors) {
      people.add(
        CastPerson(
          id: 'tmdb-person-${c['id']}',
          name: PrisvaSecurityGuard.sanitizeText(
            (c['name'] ?? '').toString(),
            maxLength: 80,
          ),
          role: PrisvaSecurityGuard.sanitizeText(
            (c['job'] ?? 'Director').toString(),
            maxLength: 40,
          ),
          department: (c['department'] ?? 'Directing').toString(),
          imageUrl: MetadataCredentialsController.buildTmdbImageUrl(
            c['profile_path'] as String?,
            size: 'w342',
            proxyUrl: proxyUrl,
          ),
        ),
      );
    }
    final cast = (credits['cast'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .take(8);
    for (final c in cast) {
      people.add(
        CastPerson(
          id: 'tmdb-person-${c['id']}',
          name: PrisvaSecurityGuard.sanitizeText(
            (c['name'] ?? '').toString(),
            maxLength: 80,
          ),
          role: PrisvaSecurityGuard.sanitizeText(
            (c['character'] ?? 'Cast').toString(),
            maxLength: 60,
          ),
          department: 'Acting',
          imageUrl: MetadataCredentialsController.buildTmdbImageUrl(
            c['profile_path'] as String?,
            size: 'w342',
            proxyUrl: proxyUrl,
          ),
        ),
      );
    }
    return people;
  }

  /// Lightweight trailer lookup for Home/Browse cards where summary endpoints
  /// omit `videos`. Retries without language restriction if localized videos are empty.
  Future<({String key, String name})?> fetchTrailerVideo({
    required MediaItem item,
    required String apiKey,
    String proxyUrl = '',
    String language = 'en-US',
  }) async {
    final tmdbId = item.tmdbId ?? _extractNumericId(item.id);
    if (tmdbId == null || !PrisvaSecurityGuard.isValidTmdbCredential(apiKey)) {
      return null;
    }
    final isSeries = item.type == MediaType.series;
    final endpoint = isSeries ? 'tv/$tmdbId/videos' : 'movie/$tmdbId/videos';
    try {
      final localized = await _get(
        endpoint,
        apiKey: apiKey,
        proxyUrl: proxyUrl,
        params: {'language': language},
      );
      final localPick = _extractTrailer(localized);
      if (localPick != null) return localPick;

      if (language.toLowerCase() != 'en-us') {
        final english = await _get(
          endpoint,
          apiKey: apiKey,
          proxyUrl: proxyUrl,
          params: {'language': 'en-US'},
        );
        return _extractTrailer(english);
      }
      return null;
    } catch (e) {
      PrisvaLogger.error('TMDB', 'Trailer lookup failed', e);
      return null;
    }
  }

  ({String key, String name})? _extractTrailer(Map<String, dynamic>? videos) =>
      pickBestYouTubeTrailer(videos);

  /// Scores all TMDB YouTube video candidates so full official 16:9 trailers
  /// beat vertical `#Shorts`, 15s/30s TV spots, and promos listed earlier.
  static ({String key, String name})? pickBestYouTubeTrailer(
    Map<String, dynamic>? videos,
  ) {
    final list = (videos?['results'] as List? ?? const [])
        .whereType<Map<String, dynamic>>();

    ({String key, String name})? best;
    var bestScore = -9999;

    for (final v in list) {
      if (v['site'] != 'YouTube') continue;
      final type = (v['type'] ?? '').toString();
      if (type != 'Trailer' && type != 'Teaser' && type != 'Clip') continue;

      final safeId = PrisvaSecurityGuard.sanitizeYouTubeId(v['key'] as String?);
      if (safeId == null) continue;

      final rawName = (v['name'] ?? 'Official Trailer').toString();
      final lower = rawName.toLowerCase();

      var score = 0;
      if (v['official'] == true) score += 100;
      if (type == 'Trailer') {
        score += 60;
      } else if (type == 'Teaser') {
        score += 20;
      } else {
        score -= 20;
      }

      if (lower.contains('official trailer')) {
        score += 40;
      } else if (lower.contains('main trailer') ||
          lower.contains('final trailer')) {
        score += 30;
      } else if (lower.contains('trailer')) {
        score += 18;
      } else if (lower.contains('pv')) {
        score += 14;
      } else if (lower.contains('teaser')) {
        score += 8;
      }

      // Strongly deprioritize vertical #Shorts, 15s/30s TV spots, and promos
      // so full horizontal widescreen trailers win first.
      if (lower.contains('#short') ||
          lower.contains('shorts') ||
          lower.contains('vertical') ||
          lower.contains('tv spot') ||
          lower.contains('promo') ||
          lower.contains('featurette') ||
          lower.contains('clip') ||
          lower.contains('30s') ||
          lower.contains('15s')) {
        score -= 45;
      }

      final size = (v['size'] as num?)?.toInt() ?? 0;
      if (size >= 1080) {
        score += 12;
      } else if (size >= 720) {
        score += 6;
      }
      if ((v['iso_639_1'] ?? '').toString().toLowerCase() == 'en') {
        score += 4;
      }

      if (score > bestScore) {
        bestScore = score;
        best = (
          key: safeId,
          name: PrisvaSecurityGuard.sanitizeText(rawName, maxLength: 80),
        );
      }
    }
    return best;
  }

  static int? _extractNumericId(String id) {
    final parts = id.split('-');
    return int.tryParse(parts.last);
  }

  static String? _formatRuntime(int? minutes) {
    if (minutes == null || minutes <= 0) return null;
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  static String _shortMonthDay(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }
}

final tmdbMetadataServiceProvider = Provider<TmdbMetadataService>((ref) {
  return TmdbMetadataService(ref.watch(resilientDioClientProvider));
});
