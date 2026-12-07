import 'package:material_ui/material_ui.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

part 'anilist_jikan_extensions.dart';
part 'anilist_jikan_parsers.dart';

/// Zero-key live Anime provider backed by AniList GraphQL + Kitsu Edge CDN
/// fallback + Jikan (MAL) tertiary fallback (with optional Cloudflare proxy).
class AniListJikanService {
  AniListJikanService(this._client);

  static final Uri _anilistEndpoint = Uri.parse('https://graphql.anilist.co');
  static const Map<String, String> _kitsuHeaders = {
    'Accept': 'application/vnd.api+json',
  };

  final ResilientDioClient _client;

  static Uri kitsuTrendingUri({int limit = 12}) =>
      Uri.parse('https://kitsu.io/api/edge/trending/anime?limit=$limit');

  static Uri kitsuSearchUri(String queryText, {int limit = 10}) => Uri.https(
    'kitsu.io',
    '/api/edge/anime',
    {'filter[text]': queryText, 'page[limit]': '$limit'},
  );

  static Uri kitsuDetailUri(int kitsuId) =>
      Uri.parse('https://kitsu.io/api/edge/anime/$kitsuId');

  static Uri jikanUri(String pathWithQuery, {String proxyUrl = ''}) {
    final trimmedProxy = proxyUrl.trim();
    if (trimmedProxy.isNotEmpty) {
      final base = trimmedProxy.endsWith('/')
          ? trimmedProxy.substring(0, trimmedProxy.length - 1)
          : trimmedProxy;
      return Uri.parse('$base/jikan$pathWithQuery');
    }
    return Uri.parse('https://api.jikan.moe$pathWithQuery');
  }

  Future<List<MediaItem>> fetchTrendingAnime({
    bool includeAdult = false,
    String proxyUrl = '',
  }) async {
    const query = r'''
      query ($isAdult: Boolean) {
        Page(page: 1, perPage: 12) {
          media(type: ANIME, sort: TRENDING_DESC, isAdult: $isAdult) {
            id
            title { english romaji }
            description(asHtml: false)
            episodes
            duration
            averageScore
            seasonYear
            status
            genres
            coverImage { extraLarge large }
            bannerImage
            trailer { id site }
            studios(isMain: true) { nodes { name } }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';

    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {
          'query': query,
          'variables': {'isAdult': includeAdult},
        },
      );
      final resData = res.data;
      final root = resData is Map<String, dynamic> ? resData : null;
      final media =
          ((root?['data'] as Map<String, dynamic>?)?['Page']
                  as Map<String, dynamic>?)?['media']
              as List? ??
          const [];

      final items = media
          .whereType<Map<String, dynamic>>()
          .map(_mapAniListMedia)
          .toList();
      if (items.isNotEmpty) {
        PrisvaLogger.log('AniList', 'Fetched ${items.length} live anime');
        return items;
      }
    } catch (e) {
      PrisvaLogger.error('AniList', 'AniList fetch failed, trying Jikan', e);
    }

    // Tier 2: Kitsu Edge CDN fallback (Cloudflare-backed, zero-key)
    try {
      final res = await _client.getJson(
        kitsuTrendingUri(limit: 12),
        headers: _kitsuHeaders,
        maxRetries: 0,
      );
      final items = _parseKitsuList(res.data, includeAdult: includeAdult);
      if (items.isNotEmpty) {
        PrisvaLogger.log(
          'Kitsu',
          'Fallback fetched ${items.length} live anime',
        );
        return items;
      }
    } catch (e) {
      PrisvaLogger.error(
        'Kitsu',
        'Fallback anime fetch failed, trying Jikan',
        e,
      );
    }

    // Tier 3: Jikan (MAL) tertiary fallback
    try {
      final res = await _client.getJson(
        jikanUri('/v4/top/anime?filter=airing&limit=10', proxyUrl: proxyUrl),
        maxRetries: 0,
      );
      final items = _parseJikanList(res.data);
      if (items.isNotEmpty) return items;
    } catch (e) {
      PrisvaLogger.error('Jikan', 'Tertiary anime fetch failed', e);
    }
    return const [];
  }

  Future<List<MediaItem>> searchAnime(
    String queryText, {
    bool includeAdult = false,
    String proxyUrl = '',
  }) async {
    final trimmed = queryText.trim();
    if (trimmed.isEmpty) return const [];

    const query = r'''
      query ($search: String, $isAdult: Boolean) {
        Page(page: 1, perPage: 10) {
          media(type: ANIME, search: $search, sort: POPULARITY_DESC, isAdult: $isAdult) {
            id
            title { english romaji }
            description(asHtml: false)
            episodes
            duration
            averageScore
            seasonYear
            status
            genres
            coverImage { extraLarge large }
            bannerImage
            trailer { id site }
            studios(isMain: true) { nodes { name } }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';

    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {
          'query': query,
          'variables': {'search': trimmed, 'isAdult': includeAdult},
        },
      );
      final resData = res.data;
      final root = resData is Map<String, dynamic> ? resData : null;
      final media =
          ((root?['data'] as Map<String, dynamic>?)?['Page']
                  as Map<String, dynamic>?)?['media']
              as List? ??
          const [];
      final items = media
          .whereType<Map<String, dynamic>>()
          .map(_mapAniListMedia)
          .toList();
      if (items.isNotEmpty) return items;
    } catch (e) {
      PrisvaLogger.error('AniList', 'Search failed, trying Kitsu', e);
    }

    // Tier 2: Kitsu Edge search fallback
    try {
      final res = await _client.getJson(
        kitsuSearchUri(trimmed, limit: 10),
        headers: _kitsuHeaders,
        maxRetries: 0,
      );
      final items = _parseKitsuList(res.data, includeAdult: includeAdult);
      if (items.isNotEmpty) return items;
    } catch (e) {
      PrisvaLogger.error('Kitsu', 'Search fallback failed, trying Jikan', e);
    }

    // Tier 3: Jikan search fallback
    try {
      final res = await _client.getJson(
        jikanUri(
          '/v4/anime?q=${Uri.encodeQueryComponent(trimmed)}&limit=10${includeAdult ? '' : '&sfw=true'}',
          proxyUrl: proxyUrl,
        ),
        maxRetries: 0,
      );
      return _parseJikanList(res.data);
    } catch (e) {
      PrisvaLogger.error('Jikan', 'Search fallback failed', e);
      return const [];
    }
  }

  Future<MediaDetailBundle?> fetchAnimeDetail(MediaItem baseItem) async {
    final anilistId =
        baseItem.anilistId ?? int.tryParse(baseItem.id.split('-').last);
    if (anilistId == null) return null;

    const query = r'''
      query ($id: Int) {
        Media(id: $id, type: ANIME) {
          id
          idMal
          title { english romaji }
          description(asHtml: false)
          format
          episodes
          duration
          averageScore
          seasonYear
          status
          genres
          coverImage { extraLarge }
          bannerImage
          trailer { id site }
          studios(isMain: true) { nodes { name } }
          nextAiringEpisode { episode airingAt }
          streamingEpisodes { title thumbnail }
          relations {
            edges {
              relationType
              node {
                id
                title { english romaji }
                format
                episodes
                seasonYear
                startDate { year }
                type
                coverImage { large }
              }
            }
          }
          characters(perPage: 6, sort: ROLE) {
            edges {
              role
              node {
                id
                name { full native }
                favourites
                description(asHtml: false)
                image { large }
              }
              voiceActors(language: JAPANESE, sort: FAVOURITES_DESC) {
                id
                name { full native }
                languageV2
                description(asHtml: false)
                image { large }
              }
            }
          }
          recommendations(sort: RATING_DESC, perPage: 8) {
            nodes {
              mediaRecommendation {
                id
                title { english romaji }
                episodes
                averageScore
                seasonYear
                genres
                coverImage { extraLarge large }
                bannerImage
              }
            }
          }
        }
      }
    ''';

    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {
          'query': query,
          'variables': {'id': anilistId},
        },
      );
      final resData = res.data;
      final root = resData is Map<String, dynamic> ? resData : null;
      final raw =
          (root?['data'] as Map<String, dynamic>?)?['Media']
              as Map<String, dynamic>?;
      if (raw == null) return null;

      final mappedItem = _mapAniListMedia(raw);
      final nextEp = raw['nextAiringEpisode'] as Map<String, dynamic>?;
      final nextEpNumber = nextEp?['episode'] as int?;
      final nextAirDate = nextEp?['airingAt'] is int
          ? DateTime.fromMillisecondsSinceEpoch(
              (nextEp!['airingAt'] as int) * 1000,
            )
          : null;
      final epCount =
          (raw['episodes'] as int?) ??
          (nextEpNumber != null && nextEpNumber > 1 ? nextEpNumber : 12);
      final streamingEps = (raw['streamingEpisodes'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();

      final safeCount = epCount.clamp(1, 2000);
      final episodes = List.generate(safeCount, (i) {
        final num = i + 1;
        final isUpcoming =
            nextEpNumber != null && num >= nextEpNumber && nextAirDate != null;
        final streamed = i < streamingEps.length ? streamingEps[i] : null;
        final streamedTitle = streamed?['title']?.toString().trim();
        final streamedThumb = streamed?['thumbnail']?.toString();
        return EpisodeItem(
          id: 'al-ep-$anilistId-$num',
          seasonNumber: 1,
          episodeNumber: num,
          title: (streamedTitle != null && streamedTitle.isNotEmpty)
              ? PrisvaSecurityGuard.sanitizeText(streamedTitle, maxLength: 100)
              : 'Episode $num',
          summary: isUpcoming
              ? 'Scheduled simulcast broadcast.'
              : 'Available in 1080p SUB/DUB.',
          runtimeMinutes: (raw['duration'] as int?) ?? 24,
          airDate: isUpcoming ? nextAirDate : null,
          stillUrl:
              streamedThumb ?? mappedItem.backdropUrl ?? mappedItem.posterUrl,
        );
      });

      final rawFormat = _formatLabel(raw['format']);
      final rawEdges =
          ((raw['relations'] as Map<String, dynamic>?)?['edges'] as List? ??
                  const [])
              .whereType<Map<String, dynamic>>();
      final relatedById = <String, WatchOrderNode>{};
      for (final edge in rawEdges) {
        final relType = (edge['relationType'] ?? 'RELATED')
            .toString()
            .toUpperCase();
        final node = edge['node'] as Map<String, dynamic>?;
        if (node == null || node['type'] != 'ANIME' || relType == 'CHARACTER') {
          continue;
        }
        final titles = node['title'] as Map<String, dynamic>? ?? const {};
        final title = PrisvaSecurityGuard.sanitizeText(
          (titles['english'] ?? titles['romaji'] ?? '').toString(),
          maxLength: 100,
        );
        if (title.isEmpty) continue;
        final nodeId = 'al-${node['id']}';
        final startYear =
            (node['startDate'] as Map<String, dynamic>?)?['year'] as int?;
        relatedById.putIfAbsent(
          nodeId,
          () => WatchOrderNode(
            mediaId: nodeId,
            relationType: relType,
            title: title,
            year: (node['seasonYear'] as int?) ?? startYear ?? 2024,
            type: MediaType.anime,
            posterUrl:
                (node['coverImage'] as Map<String, dynamic>?)?['large']
                    as String?,
            formatLabel: _formatLabel(node['format']),
            episodeCount: node['episodes'] as int?,
          ),
        );
      }

      if (relatedById.isNotEmpty) {
        relatedById[mappedItem.id] = WatchOrderNode(
          mediaId: mappedItem.id,
          relationType: 'MAIN',
          title: mappedItem.title,
          year: mappedItem.year,
          type: MediaType.anime,
          posterUrl: mappedItem.posterUrl,
          formatLabel: rawFormat ?? 'TV',
          episodeCount: raw['episodes'] as int?,
          isCurrent: true,
        );
      }

      final watchOrder = relatedById.values.toList()
        ..sort(_compareWatchOrderNodes);
      final cappedWatchOrder = watchOrder.take(30).toList();

      final characters =
          ((raw['characters'] as Map<String, dynamic>?)?['edges'] as List? ??
                  const [])
              .whereType<Map<String, dynamic>>()
              .map((edge) {
                final node = edge['node'] as Map<String, dynamic>? ?? const {};
                final names = node['name'] as Map<String, dynamic>? ?? const {};
                final vas = (edge['voiceActors'] as List? ?? const [])
                    .whereType<Map<String, dynamic>>()
                    .map((va) {
                      final vaName =
                          va['name'] as Map<String, dynamic>? ?? const {};
                      return VoiceActorProfile(
                        id: 'al-va-${va['id']}',
                        name: PrisvaSecurityGuard.sanitizeText(
                          (vaName['full'] ?? '').toString(),
                          maxLength: 80,
                        ),
                        nativeName: (vaName['native'] ?? '').toString(),
                        language: (va['languageV2'] ?? 'Japanese').toString(),
                        roleCountLabel: 'Voice Actor',
                        bio: PrisvaSecurityGuard.sanitizeText(
                          _splitBioAndSpoilers(
                            (va['description'] ?? '').toString(),
                          ).bio,
                          maxLength: 400,
                        ),
                        imageUrl:
                            (va['image'] as Map<String, dynamic>?)?['large']
                                as String?,
                      );
                    })
                    .toList();
                final parsedChar = _splitBioAndSpoilers(
                  (node['description'] ?? '').toString(),
                );
                return AnimeCharacterProfile(
                  id: 'al-char-${node['id']}',
                  name: PrisvaSecurityGuard.sanitizeText(
                    (names['full'] ?? '').toString(),
                    maxLength: 80,
                  ),
                  nativeName: (names['native'] ?? '').toString(),
                  roleLabel: (edge['role'] ?? 'MAIN').toString(),
                  favoritesCount: '${node['favourites'] ?? 0} Favorites',
                  bio: PrisvaSecurityGuard.sanitizeText(
                    parsedChar.bio,
                    maxLength: 500,
                  ),
                  spoilerBio: PrisvaSecurityGuard.sanitizeText(
                    parsedChar.spoiler,
                    maxLength: 400,
                  ),
                  imageUrl:
                      (node['image'] as Map<String, dynamic>?)?['large']
                          as String?,
                  seiyuu: vas,
                );
              })
              .toList();

      final recsRaw =
          ((raw['recommendations'] as Map<String, dynamic>?)?['nodes']
                      as List? ??
                  const [])
              .whereType<Map<String, dynamic>>()
              .map((n) => n['mediaRecommendation'])
              .whereType<Map<String, dynamic>>()
              .map(_mapAniListMedia)
              .toList();

      final malId = raw['idMal'] as int?;
      final resolvedTrailerId =
          mappedItem.trailerKey ??
          (malId != null && malId > 0
              ? await _fetchJikanTrailerYouTubeId(malId)
              : null);

      return MediaDetailBundle(
        item: mappedItem,
        episodes: episodes,
        watchOrder: cappedWatchOrder,
        characters: characters,
        recommendations: recsRaw,
        trailerYouTubeId: resolvedTrailerId,
        trailerTitle: '${mappedItem.title} · Official PV',
      );
    } catch (e) {
      PrisvaLogger.error('AniList', 'Detail fetch failed', e);
      return null;
    }
  }

  /// Resolves a YouTube PV/trailer ID via Jikan (MAL) when AniList omits `trailer`.
  Future<String?> _fetchJikanTrailerYouTubeId(int malId) async {
    try {
      final videosRes = await _client
          .getJson(jikanUri('/v4/anime/$malId/videos'), maxRetries: 0)
          .timeout(const Duration(seconds: 4));
      final videosData =
          (videosRes.data as Map<String, dynamic>?)?['data']
              as Map<String, dynamic>?;
      final promos = videosData?['promo'] as List? ?? const [];
      for (final p in promos.whereType<Map<String, dynamic>>()) {
        final id = _extractSanitizedYouTubeId(
          p['trailer'] as Map<String, dynamic>?,
        );
        if (id != null) return id;
      }

      final detailRes = await _client
          .getJson(jikanUri('/v4/anime/$malId'), maxRetries: 0)
          .timeout(const Duration(seconds: 4));
      final detailData =
          (detailRes.data as Map<String, dynamic>?)?['data']
              as Map<String, dynamic>?;
      return _extractSanitizedYouTubeId(
        detailData?['trailer'] as Map<String, dynamic>?,
      );
    } catch (_) {
      return null;
    }
  }
}

final anilistJikanServiceProvider = Provider<AniListJikanService>((ref) {
  return AniListJikanService(ref.watch(resilientDioClientProvider));
});
